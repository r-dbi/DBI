# S7 dispatch does not find methods for an abstract S7 class from an S4 subclass of it

An S7 method registered for an S7 class is not found for an object of an S4 class that extends that S7 class through `S4_register()`, if the S7 class is abstract. For a concrete S7 parent it is found.

## Reprex

With S7 1.0.0 from CRAN:

``` r
library(S7)
packageVersion("S7")
#> [1] '1.0.0'

Base <- new_class("Base", abstract = TRUE)
S4_register(Base)
methods::setClass("Child4", contains = "Base")
x <- methods::new("Child4")

describe <- new_generic("describe", "x")
method(describe, Base) <- function(x) "method for Base"
describe(x)
#> Error:
#> ! Can't find method for `describe(S4<Child4>)`.
# Expected: "method for Base"

# S4 sees the inheritance:
methods::is(x, "Base")
#> [1] TRUE

# S7 looks for a method under the S4 name of the registered class,
# but the method is registered under the S7 name:
method_explain(describe, object = x)
#>    describe([S4/Child4])
#>    describe([S4/Base])
#>    describe([ANY])
```

## Expected and actual

Expected: `describe(x)` finds the method registered for `Base`, as S4 dispatch would, and as S7 dispatch does when `Base` is concrete. Actual: "Can't find method".

## Cause

For an S4 object, `obj_dispatch()` builds the dispatch vector from the S4 class hierarchy with `S4_class_name()`, which names every class `S4/<package>::<class>`. The S4 class that `S4_register()` creates for an S7 class gets the same treatment, so the S4 subclass dispatches on `S4/Base`, while `method<-` registered the method under the S7 name `Base`. (For a concrete S7 parent, `setOldClass()` makes `is_oldClass()` true, and the bare name is used, which is why that case works.)

## Proposed fix

In `S4_class_name()`, recognize an S4 class that `S4_register()` created for an S7 class, by the `_S7_class` slot of its prototype whose name matches the S4 class name, and use the S7 class name for it. This covers dispatch and method registration with `methods::getClass()` of such a class alike. With the patch, the reprex returns `"method for Base"`, and S7's test suite passes unchanged.

```diff
@@ S4_class_name()
+# The S7 class that `x`, an S4 class definition, was registered for, or NULL.
+# S4_register_class() stores the S7 class in the prototype's `_S7_class` slot;
+# S4 subclasses inherit that prototype, so the names must match too.
+S4_registered_S7_class <- function(x) {
+  S7_class <- .Call(S7_class_, x@prototype)
+  if (
+    is_class(S7_class) &&
+      identical(S7_class_name(S7_class), as.character(x@className))
+  ) {
+    S7_class
+  }
+}
+
 S4_class_name <- function(x) {
+  # An S4 class that S4_register() created for an S7 class stands for that
+  # S7 class: S4 subclasses then find methods registered for the S7 parent.
+  S7_class <- S4_registered_S7_class(x)
+  if (!is.null(S7_class)) {
+    return(S7_class_name(S7_class))
+  }
+
   if (is_oldClass(x)) {
```

This matters for a package that moves its base classes to abstract S7 classes while other, already installed packages extend them with `setClass(contains = )`: their objects can then use methods the package registers for its S7 classes.


Found while investigating a move of DBI's classes and generics from S4 to S7, in https://github.com/r-dbi/DBI/pull/795. The experiment record with the adapted S7 and the complete patch is at https://github.com/r-dbi/DBI/tree/e7387806ce1d39e6cc941946fa0266484a06036b/experiments/2026-11-29-s7-vendored.
