# `S4_register()` fails for a concrete subclass of a registered abstract S7 class

`S4_register()` of a concrete S7 class fails when its parent is an abstract S7 class that is registered with S4 itself. So an S4 method registered for the abstract parent with `method<-` never reaches the subclass.

## Reprex

With S7 1.0.0 from CRAN:

``` r
library(S7)
packageVersion("S7")
#> [1] '1.0.0'

Base <- new_class("Base", abstract = TRUE)
S4_register(Base)
Child <- new_class("Child", parent = Base)
S4_register(Child)
#> Error in `methods::setOldClass()`:
#> ! inconsistent old-style class information for "Base"; the class is defined but does not extend "S7_object" and is not valid as the data part
# Expected: "Child", invisibly

# So an S4 method for the abstract parent does not reach the child:
methods::setGeneric("g4", function(x) standardGeneric("g4"))
#> [1] "g4"
method(g4, Base) <- function(x) "S4 method for Base"
g4(Child())
#> Error:
#> ! unable to find an inherited method for function 'g4' for signature 'x = "Child"'
# Expected: "S4 method for Base"
```

## Expected and actual

Expected: `S4_register(Child)` registers `Child`, and `g4(Child())` finds the S4 method for `Base`. Actual: `setOldClass()` errors with "inconsistent old-style class information for "Base"", and S4 dispatch then finds no method.

## Cause

`S4_register_class()` passes the full dispatch vector of `Child`, `c("Child", "Base", "S7_object")`, to `setOldClass()`. But an abstract class is registered as a virtual S4 class with `setClass()`, not as an old class, so `setOldClass()` rejects it.

## Proposed fix

Pass `setOldClass()` only the classes below the first abstract ancestor, as `S4_old_classes()` already computes for S7 classes with an S4 ancestor. The S4 class that `S4_register_class()` creates for `Child` already extends the virtual S4 class of `Base`, so S4 dispatch finds methods for `Base`. With the patch, `S4_register(Child)` returns `"Child"`, `g4(Child())` returns `"S4 method for Base"`, and S7's test suite passes unchanged.

```diff
@@ S4_reified_old_classes()
     return(c(S4_old_classes(class), "S7_object"))
   }
 
+  # An abstract ancestor is registered as a virtual S4 class, not as an old
+  # class, so setOldClass() can't take it, nor the classes above it.
+  # The S4 class created for `class` already extends it.
+  old_classes <- S4_old_classes(class)
+  if (length(old_classes) > 0) {
+    return(old_classes)
+  }
+
   class_dispatch(class)
 }
```

In DBI, this is what an S7 backend needs: its connection class extends DBI's abstract `DBIConnection` and must be registered with S4 to get methods for DBI's S4 generics.


Found while investigating a move of DBI's classes and generics from S4 to S7, in https://github.com/r-dbi/DBI/pull/795. The experiment record with the adapted S7 and the complete patch is at https://github.com/r-dbi/DBI/tree/ca42bd8ff5d03616d78499f22eccd6799bc1a8b8/experiments/2026-11-29-s7-vendored.
