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
