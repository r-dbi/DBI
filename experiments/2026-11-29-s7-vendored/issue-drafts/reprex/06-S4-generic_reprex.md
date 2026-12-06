``` r
library(S7)
packageVersion("S7")
#> [1] '1.0.0'

area <- new_generic("area", "shape")
Circle <- new_class("Circle", properties = list(r = class_numeric))
method(area, Circle) <- function(shape) pi * shape@r^2

# An S7 generic is not an S4 generic, so an installed package whose NAMESPACE has
# exportMethods(area) or importMethodsFrom(<pkg>, area) no longer loads
# once the generic moves from S4 to S7:
methods::is(area, "genericFunction")
#> [1] FALSE
# Expected: a way to get TRUE here

# setMethod(), as in packages written for the S4 generic,
# creates a new S4 generic that masks the S7 generic:
methods::setClass("Square4", slots = c(side = "numeric"))
methods::setMethod("area", "Square4", function(shape) shape@side^2)
#> Creating a generic function from function 'area' in the global environment
class(area)
#> [1] "standardGeneric"
#> attr(,"package")
#> [1] "methods"
# Expected: one generic with both methods
area(methods::new("Square4", side = 2))
#> [1] 4
area(Circle(r = 1))
#> Error in `S7_dispatch()`:
#> ! Must be called from within an S7 generic.
```
