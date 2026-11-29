``` r
library(S7)
packageVersion("S7")
#> [1] '1.0.0.9000'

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
#> 1 S4 generic, S4 object  926.9ns   1.57µs
#> 2 S7 generic, S4 object   6.05µs  11.34µs
#> 3 S7 generic, S7 object   3.07µs   4.39µs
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
#> 1 S7:::obj_dispatch(o4)   5.29µs
```
