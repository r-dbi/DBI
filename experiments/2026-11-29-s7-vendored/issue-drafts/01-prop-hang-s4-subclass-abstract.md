# `prop()` never returns for an S4 subclass of an abstract S7 class

`prop()` loops forever when called on an object of an S4 class that extends an abstract S7 class registered with `S4_register()`. The same works for a concrete S7 parent.

## Reprex

With S7 1.0.0 from CRAN:

``` r
library(S7)
packageVersion("S7")
#> [1] '1.0.0'

Base <- new_class("Base", abstract = TRUE, properties = list(a = class_numeric))
S4_register(Base)
methods::setClass("Child4", contains = S4_contains(Base))

# prop() runs in a separate process, because it never returns
callr::r(
  function() {
    library(S7)
    Base <- new_class(
      "Base",
      abstract = TRUE,
      properties = list(a = class_numeric)
    )
    S4_register(Base)
    methods::setClass("Child4", contains = S4_contains(Base))
    x <- methods::new("Child4", a = 1)
    prop(x, "a")
  },
  timeout = 5
)
#> Error:
#> ! ! callr timed out
# Expected: 1

# The C-level check in prop() rejects the object,
# but the R-level check_is_S7() that is meant to signal the error accepts it:
x <- methods::new("Child4", a = 1)
check_is_S7(x)
# Expected: the same verdict as prop(): an error if prop() rejects x, nothing if it accepts it
S7_inherits(x)
#> [1] TRUE
```

## Expected and actual

Expected: `prop(x, "a")` returns `1`, as it does when `Base` is not abstract, or signals an error. Actual: it never returns. It cannot be interrupted either, which the reprex does not show: it follows from the busy loop `while(1);` in C, which never checks for an interrupt (https://github.com/RConsortium/S7/blob/584d1a160acede153f1891a42268ad719387e9c9/src/prop.c#L97, tag v1.0.0).

## Cause

The C function `prop_()` checks `is_s7_object()`, which looks for `"S7_object"` in the class or in the `.S3Class` slot. An S4 class that extends an abstract S7 class has neither, because `S4_register()` registers an abstract class as a virtual S4 class without `setOldClass()`. `prop_()` then calls `signal_is_not_S7()`, which calls the R function `check_is_S7()` to signal the error and follows it with `while(1);` (https://github.com/RConsortium/S7/blob/584d1a160acede153f1891a42268ad719387e9c9/src/prop.c#L97). But `check_is_S7()` uses `has_S7_class()`, which finds the `_S7_class` slot that the S4 subclass inherits from the registered class's prototype, so it returns without an error, and the C code spins.

## Proposed fix

Make `is_s7_object()` agree with `has_S7_class()` for S4 objects that carry a stored class, and error instead of looping if the two ever disagree again. With this patch, `prop(x, "a")` returns `1`, and S7's own test suite passes unchanged (615 tests).

```diff
diff -ruN S7-1.0.0/src/prop.c S7/src/prop.c
--- S7-1.0.0/src/prop.c
+++ S7/src/prop.c
@@ -94,7 +94,9 @@
 
   // will signal error
   eval_here(Rf_lang2(check_is_S7, object));
-  while(1);
+  // check_is_S7() returned: it and is_s7_object() disagree.
+  // Error instead of looping forever.
+  Rf_error("Internal error: `object` is an S7 object for check_is_S7() only.");
 }
 
 
@@ -206,7 +208,11 @@
 
 static inline
 Rboolean is_s7_object(SEXP object) {
-  return inherits2(object, "S7_object");
+  // An S4 subclass of an abstract S7 class has no "S7_object" in its class,
+  // but carries the stored class in its `_S7_class` slot. Agree with
+  // has_S7_class() in R, which signal_is_not_S7() relies on to signal.
+  return inherits2(object, "S7_object") ||
+    (Rf_isS4(object) && get_S7_class(object) != R_NilValue);
 }
 
 static inline
```


Found while investigating a move of DBI's classes and generics from S4 to S7, in https://github.com/r-dbi/DBI/pull/795. The experiment record with the adapted S7 and the complete patch is at https://github.com/r-dbi/DBI/tree/e7387806ce1d39e6cc941946fa0266484a06036b/experiments/2026-11-29-s7-vendored.
