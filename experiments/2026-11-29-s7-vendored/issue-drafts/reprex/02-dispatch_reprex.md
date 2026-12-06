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
