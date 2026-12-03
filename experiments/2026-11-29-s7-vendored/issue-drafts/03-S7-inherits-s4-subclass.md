# `S7_inherits()` is `FALSE` for an S4 subclass of a registered abstract S7 class

`S7_inherits(x, Base)` returns `FALSE` for an object of an S4 class that extends the abstract S7 class `Base` registered with `S4_register()`, although `methods::is()` and `inherits()` both return `TRUE`.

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

S7_inherits(x, Base)
#> [1] FALSE
# Expected: TRUE

# S4 and base R see the inheritance:
methods::is(x, "Base")
#> [1] TRUE
inherits(x, "Base")
#> [1] TRUE
```

## Expected and actual

Expected: `TRUE`, as from `methods::is()`. Actual: `FALSE`.

## Cause

For an S7 class, `class_inherits()` requires `"S7_object"` in the class of `x`. An S4 object has only its S4 class there, and for an abstract parent, no `.S3Class` slot either.

## Proposed fix

For an S4 object that does not inherit from `"S7_object"`, test with `methods::is()` against the S4 class registered for the S7 class, if there is one. With the patch, the reprex returns `TRUE`, and S7's test suite passes unchanged.

```diff
diff -ruN S7-1.0.0/R/class-spec.R S7/R/class-spec.R
--- S7-1.0.0/R/class-spec.R
+++ S7/R/class-spec.R
@@ -341,7 +341,11 @@
     any = TRUE,
     S4 = methods::is(x, what),
     # Class-vector-only objects have no stored class to inspect.
-    S7 = inherits(x, "S7_object") && inherits(x, S7_class_name(what)),
+    S7 = if (isS4(x) && !inherits(x, "S7_object")) {
+      S4_inherits_S7(x, what)
+    } else {
+      inherits(x, "S7_object") && inherits(x, S7_class_name(what))
+    },
     S7_base = what$class == base_class(x),
     S7_union = some(what$classes, class_inherits, x = x),
     S7_S3 = !isS4(x) &&
@@ -350,6 +354,18 @@
   )
 }
 
+# An S4 object inherits from an S7 class that is registered with S4
+# when its S4 class extends the registered S4 class,
+# as for an S4 subclass created with `setClass(contains = S4_contains(class))`
+# or with `contains =` naming the registered class.
+S4_inherits_S7 <- function(x, what) {
+  name <- S7_class_name(what)
+  def <- methods::getClassDef(name)
+  !is.null(def) &&
+    !is.null(S4_registered_S7_class(def)) &&
+    methods::is(x, name)
+}
+
 class_inherits_external <- function(x, what) {
   if (!inherits(x, "S7_object")) {
     return(FALSE)
```

The patch relies on `S4_registered_S7_class()` from the proposed fix for dispatch on such objects (a separate issue).


Found while investigating a move of DBI's classes and generics from S4 to S7, in https://github.com/r-dbi/DBI/pull/795. The experiment record with the adapted S7 and the complete patch is at https://github.com/r-dbi/DBI/tree/ca42bd8ff5d03616d78499f22eccd6799bc1a8b8/experiments/2026-11-29-s7-vendored.
