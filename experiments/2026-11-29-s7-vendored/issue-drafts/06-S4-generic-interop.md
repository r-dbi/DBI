# Feature request: S7 generics that are also S4 generics, to move a generic from S4 to S7 without breaking installed packages

A package that owns widely used S4 generics, such as DBI, cannot move them to S7 one release at a time: once a generic is an S7 generic, packages installed against the S4 generic break until they are changed and reinstalled. A way to create an S7 generic that also is an S4 generic, with S4 methods dispatched first and S7 methods after, would allow the move without upgrading all dependent packages at the same time.

## Reprex

With S7 1.0.0 from CRAN:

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

In packages, it is worse: an installed package whose `NAMESPACE` has `exportMethods(area)` fails to load with "Functions found when exporting methods from the namespace '<pkg>' which are not S4 generic: 'area'". One with `setMethod()` and `import(<pkg>)` installs, but registers its methods on a new S4 generic in its own namespace, which the S7 generic does not see. An earlier experiment record in the same pull request, https://github.com/r-dbi/DBI/tree/e7387806ce1d39e6cc941946fa0266484a06036b/experiments/2026-11-29-s7, shows both with DBI's `dbConnect()` and the RSQLite binary.

## Expected and actual

Expected: a supported way to keep one generic that S4 code can register methods for, with `setMethod()`, `exportMethods()` and `importMethodsFrom()`, and S7 code with `method<-`. Actual: the S7 generic is not an S4 generic, and `setMethod()` masks it.

## Proposal

An `S4_generic(generic)` that creates an S4 generic of the same name and formals in the calling package and links it to the S7 generic:

- The S4 generic's body is the S7 generic's body with `S7_dispatch()` replaced by `standardGeneric()`, so code before dispatch runs once in either path.
- S4 dispatch runs first and finds methods registered with `setMethod()`, at the cost of S4 dispatch.
- The S4 default method dispatches on the S7 generic's method table, reading the arguments from its own frame as `S7_dispatch()` does, without running the generic's body again.
- `method<-`, `method()` and `method_explain()` given the S4 generic use the S7 generic.

With the S7 adapted in the experiment record:

``` r
# Needs the S7 adapted in this record, which adds S4_generic()
library(S7)
packageVersion("S7")
#> [1] '1.0.0.9000'

area7 <- new_generic("area", "shape", function(shape) {
  message("generic body runs once")
  S7_dispatch()
})
S4_generic(area7)
methods::is(area, "genericFunction")
#> [1] TRUE

# S4 methods, as installed packages register them:
methods::setClass("Square4", slots = c(side = "numeric"))
methods::setMethod("area", "Square4", function(shape) shape@side^2)
area(methods::new("Square4", side = 2))
#> generic body runs once
#> [1] 4

# S7 methods, registered with method<- on the S4 generic, live in the S7 generic:
Circle <- new_class("Circle", properties = list(r = class_numeric))
method(area, Circle) <- function(shape) pi * shape@r^2
area(Circle(r = 1))
#> generic body runs once
#> [1] 3.141593
method(area, Circle)
#> <S7_method> method(area, Circle)
#> function (shape) 
#> pi * shape@r^2

# An S4 class without an S4 method falls through to S7 dispatch,
# which finds the method for an S7 parent:
Shape <- new_class("Shape", abstract = TRUE)
S4_register(Shape)
method(area, Shape) <- function(shape) NA_real_
methods::setClass("Blob4", contains = "Shape")
area(methods::new("Blob4"))
#> generic body runs once
#> [1] NA
```

In the record, DBI's `dbConnect()`, `dbDisconnect()` and `dbGetQuery()` made this way, with DBI's own methods for them registered with `method<-`, kept the RSQLite and duckdb binaries built against the S4 DBI working without reinstalling, and an S7 backend registered its methods with `method<-` in the same session. RSQLite's test suite, which includes DBItest, passed against its binary with this DBI. The record also has the cost: with this DBI, `dbGetQuery()` on RSQLite goes through S4 dispatch to the S4 default method, then S7 dispatch on the S4 connection, and a small query took 9 to 27 µs (5 to 14 %) longer than with the S4 DBI in the recorded run; timings vary between runs, and another run gave 10 to 40 µs (5 to 22 %). With the S4 generic, dispatch on an S4 object with an S4 method took 0.92 µs, on an S7 object with an S7 method 4.0 µs, and on an S4 subclass of an abstract S7 class that finds the S7 method for its parent 7.3 µs.

Limits: by design, methods registered with `setMethod()` take precedence over S7 methods, even for a less specific class, so the owning package should register all of its own methods with `method<-` (the record did not test such a conflict). In the record, S4 code that asks for the owning package's methods by name, such as `getMethod("dbGetQuery", c("DBIConnection", "character"))` or `existsMethod()`, no longer finds them, while `callNextMethod()` from an S4 method reaches them through the S4 default method. The implementation in the record is a new `R/S4-generic.R` of about 120 lines, half of them documentation, plus a few lines that let `as_generic()`, `method()` and `method_explain()` unwrap the S4 generic. It relies on the fixes for dispatch on S4 subclasses of S7 classes in separate issues.


Found while investigating a move of DBI's classes and generics from S4 to S7, in https://github.com/r-dbi/DBI/pull/795. The experiment record with the adapted S7 and the complete patch is at https://github.com/r-dbi/DBI/tree/e7387806ce1d39e6cc941946fa0266484a06036b/experiments/2026-11-29-s7-vendored.
