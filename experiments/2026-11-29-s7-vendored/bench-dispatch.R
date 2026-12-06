# Cost of dispatch alone, for S4 and S7 generics on S4 and S7 objects,
# with whichever S7 comes first on the library path.
# The rows for a generic created with S4_generic() need the vendored S7.
# Run as: [R_LIBS=$WORK/lib/S7] Rscript bench-dispatch.R
library(S7)
options(width = 120)
cat("R", format(getRversion()), "S7", format(packageVersion("S7")), "\n")
setClass("Base4", representation("VIRTUAL"))
setClass("Obj4", contains = "Base4", slots = c(x = "numeric"))
Base7 <- new_class("Base7", abstract = TRUE)
S4_register(Base7)
Obj7 <- new_class("Obj7", parent = Base7, properties = list(x = class_numeric))
# An S4 subclass of an abstract S7 class, as an S4 DBI backend's connection class
setClass("Sub4", contains = "Base7", slots = c(y = "numeric"))

invisible(setGeneric("f4", function(x, ...) standardGeneric("f4")))
setMethod("f4", "Base4", function(x, ...) 1)
f7 <- new_generic("f7", "x")
method(f7, getClass("Base4")) <- function(x, ...) 1
method(f7, Base7) <- function(x, ...) 1

o4 <- new("Obj4", x = 1)
o7 <- Obj7(x = 1)
s4 <- new("Sub4", y = 1)
exprs <- alist(
  `S4 generic, S4 object` = f4(o4),
  `S7 generic, S4 object` = f7(o4),
  `S7 generic, S7 object` = f7(o7),
  `S7 generic, S4 subclass of abstract S7 class` = f7(s4)
)
if (exists("S4_generic")) {
  S4_generic(new_generic("fh", "x"))
  setMethod("fh", "Base4", function(x, ...) 1)
  method(fh, Base7) <- function(x, ...) 1
  exprs <- c(
    exprs,
    alist(
      `S4_generic(), S4 object, S4 method` = fh(o4),
      `S4_generic(), S7 object, S7 method` = fh(o7),
      `S4_generic(), S4 subclass of abstract S7 class, S7 method` = fh(s4)
    )
  )
}
res <- tryCatch(f7(s4), error = function(e) conditionMessage(e))
cat("f7(s4):", res, "\n")
if (!identical(res, 1)) {
  exprs[["S7 generic, S4 subclass of abstract S7 class"]] <- NULL
}
print(
  bench::mark(exprs = exprs, min_iterations = 20000)[, c(
    "expression",
    "min",
    "median",
    "itr/sec"
  )],
  n = Inf
)
