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
