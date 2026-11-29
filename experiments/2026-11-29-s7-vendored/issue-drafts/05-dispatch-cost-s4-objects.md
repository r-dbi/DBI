# S7 dispatch on S4 objects is more than ten times slower than on S7 objects

Dispatching an S7 generic on an S4 object takes tens of microseconds per call, more than ten times the cost on an S7 object and 60 to 125 times the cost of an S4 generic on the same object, in the runs below. Almost all of it goes into computing the dispatch vector of the S4 class, which is the same on every call.

## Reprex

With S7 1.0.0 from CRAN (timings vary between runs and machines):

``` r
library(S7)
packageVersion("S7")
#> [1] '1.0.0'

methods::setClass("Obj4", slots = c(x = "numeric"))
Obj7 <- new_class("Obj7", properties = list(x = class_numeric))
methods::setGeneric("f4", function(x) standardGeneric("f4"))
#> [1] "f4"
methods::setMethod("f4", "Obj4", function(x) 1)
f7 <- new_generic("f7", "x")
method(f7, methods::getClass("Obj4")) <- function(x) 1
method(f7, Obj7) <- function(x) 1

o4 <- methods::new("Obj4", x = 1)
o7 <- Obj7(x = 1)
bench::mark(
  `S4 generic, S4 object` = f4(o4),
  `S7 generic, S4 object` = f7(o4),
  `S7 generic, S7 object` = f7(o7),
  min_iterations = 10000
)[, c("expression", "min", "median")]
#> # A tibble: 3 × 3
#>   expression                 min   median
#>   <bch:expr>            <bch:tm> <bch:tm>
#> 1 S4 generic, S4 object 597.91ns 884.06ns
#> 2 S7 generic, S4 object  40.45µs  58.98µs
#> 3 S7 generic, S7 object   3.14µs   4.74µs
# Expected: S7 dispatch on an S4 object about as fast as on an S7 object

# Most of the time goes into computing the dispatch vector of the S4 class,
# which is the same for every call:
bench::mark(S7:::obj_dispatch(o4), min_iterations = 10000)[, c(
  "expression",
  "median"
)]
#> # A tibble: 1 × 2
#>   expression              median
#>   <bch:expr>            <bch:tm>
#> 1 S7:::obj_dispatch(o4)   59.9µs
```

## Expected and actual

Expected: S7 dispatch on an S4 object costs about as much as on an S7 object. Actual: 59 µs against 4.7 µs in the run above; 106 µs against 4.4 µs in the benchmark of the experiment record linked below.

## Cause

For an S4 object, `obj_dispatch()` calls `S4_class_dispatch(methods::getClass(class(x)))` on every call, which walks `methods::extends(fullInfo = TRUE)` and calls `methods::getClass()` and `methods::is()` for each superclass.

## Proposed fix

Cache the dispatch vector per S4 class, keyed by package and class name, and use a cache entry only while `methods::getClassDef()` returns the very class definition it was computed for (an `identical()` that succeeds on the pointer). Redefining the class gives a new definition and invalidates the entry, and `S4_register()` clears the cache. With the patch, the same reprex gives a median of 11.3 µs for the S4 object against 4.4 µs for the S7 object, and 5.3 µs for `obj_dispatch()` alone; the benchmark in the record gives 7.1 µs against 3.8 µs. S7's test suite passes unchanged.

```diff
+S4_dispatch_cache <- new.env(hash = TRUE, parent = emptyenv())
+
+S4_obj_dispatch <- function(x) {
+  class <- class(x)
+  def <- methods::getClassDef(class)
+  if (is.null(def)) {
+    return(S4_class_dispatch(methods::getClass(class)))
+  }
+  key <- paste0(def@package, "::", def@className)
+  hit <- S4_dispatch_cache[[key]]
+  if (!is.null(hit) && identical(hit[[1L]], def)) {
+    return(hit[[2L]])
+  }
+  dispatch <- S4_class_dispatch(def)
+  S4_dispatch_cache[[key]] <- list(def, dispatch)
+  dispatch
+}
```

and in `obj_dispatch()`:

```diff
-    S4 = S4_class_dispatch(methods::getClass(class(x))),
+    S4 = S4_obj_dispatch(x),
```

What the cache does not notice: a superclass redefined without redefining the subclass. Moving the computation to C, or hooking into the class cache of methods, could bring the cost down further.


Found while investigating a move of DBI's classes and generics from S4 to S7, in https://github.com/r-dbi/DBI/pull/795. The experiment record with the adapted S7 and the complete patch is at https://github.com/r-dbi/DBI/tree/e7387806ce1d39e6cc941946fa0266484a06036b/experiments/2026-11-29-s7-vendored.
