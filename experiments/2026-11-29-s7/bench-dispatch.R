# Question 4: cost of dispatch alone, S4 generic versus S7 generic,
# on an S4 object and on an S7 object.
# Run as: Rscript bench-dispatch.R
library(S7)
cat("R", format(getRversion()), "S7", format(packageVersion("S7")), "\n")
setClass("Base4", representation("VIRTUAL"))
setClass("Obj4", contains = "Base4", slots = c(x = "numeric"))
Base7 <- new_class("Base7", abstract = TRUE)
Obj7 <- new_class("Obj7", parent = Base7, properties = list(x = class_numeric))

setGeneric("f4", function(x, ...) standardGeneric("f4"))
setMethod("f4", "Base4", function(x, ...) 1)
f7 <- new_generic("f7", "x")
method(f7, getClass("Base4")) <- function(x, ...) 1
method(f7, Base7) <- function(x, ...) 1

o4 <- new("Obj4", x = 1)
o7 <- Obj7(x = 1)
print(bench::mark(
  `S4 generic, S4 object` = f4(o4),
  `S7 generic, S4 object` = f7(o4),
  `S7 generic, S7 object` = f7(o7),
  min_iterations = 20000
)[, c("expression", "min", "median", "itr/sec")])
