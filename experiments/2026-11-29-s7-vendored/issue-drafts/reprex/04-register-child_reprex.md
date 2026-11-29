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
