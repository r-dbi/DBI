# Where the time of S7 dispatch goes: the calls it makes, timed one by one,
# with whichever S7 comes first on the library path.
# Run as: R_LIBS=$WORK/lib/<S7 library> Rscript bench-pieces.R
library(S7)
options(width = 120)
cat(
  "R",
  format(getRversion()),
  "S7",
  format(packageVersion("S7")),
  "from",
  basename(dirname(find.package("S7"))),
  "\n"
)
setClass("Base4", representation("VIRTUAL"))
setClass("Obj4", contains = "Base4", slots = c(x = "numeric"))
Base7 <- new_class("Base7", abstract = TRUE)
S4_register(Base7)
Obj7 <- new_class("Obj7", parent = Base7, properties = list(x = class_numeric))
invisible(setGeneric("f4", function(x, ...) standardGeneric("f4")))
setMethod("f4", "Base4", function(x, ...) 1)
f7 <- new_generic("f7", "x")
method(f7, getClass("Base4")) <- function(x, ...) 1
method(f7, Base7) <- function(x, ...) 1
o4 <- new("Obj4", x = 1)
o7 <- Obj7(x = 1)

# Closures standing in for the calls S7 dispatch makes besides the lookup:
# the generic, S7_dispatch(), the test for a missing argument, the method
method1 <- function(x, ...) 1
missing1 <- function(x) missing(x)
nested <- function(x, ...) {
  missing1(x)
  method1(x, ...)
}
generic3 <- function(x, ...) nested(x, ...)
d4 <- S7:::obj_dispatch(o4)
d7 <- S7:::obj_dispatch(o7)
print(
  bench::mark(
    exprs = alist(
      `S4 generic, S4 object` = f4(o4),
      `S7 generic, S7 object` = f7(o7),
      `S7 generic, S4 object` = f7(o4),
      `one closure call` = method1(o7),
      `four nested closure calls` = generic3(o7),
      `obj_dispatch() in R, S7 object` = S7:::obj_dispatch(o7),
      `obj_dispatch() in R, S4 object` = S7:::obj_dispatch(o4),
      `S4_obj_dispatch() in R, cached` = S7:::S4_obj_dispatch(o4),
      `methods::getClassDef()` = methods::getClassDef("Obj4"),
      `method lookup in C, S7 dispatch vector` = .Call(
        S7:::method_,
        f7,
        list(d7)
      ),
      `method lookup in C, S4 dispatch vector` = .Call(
        S7:::method_,
        f7,
        list(d4)
      )
    ),
    min_iterations = 20000,
    check = FALSE
  )[, c("expression", "min", "median")],
  n = Inf
)
