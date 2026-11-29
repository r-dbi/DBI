# Needs the S7 adapted in this record, which adds S4_generic()
library(S7)
packageVersion("S7")

area7 <- new_generic("area", "shape", function(shape) {
  message("generic body runs once")
  S7_dispatch()
})
S4_generic(area7)
methods::is(area, "genericFunction")

# S4 methods, as installed packages register them:
methods::setClass("Square4", slots = c(side = "numeric"))
methods::setMethod("area", "Square4", function(shape) shape@side^2)
area(methods::new("Square4", side = 2))

# S7 methods, registered with method<- on the S4 generic, live in the S7 generic:
Circle <- new_class("Circle", properties = list(r = class_numeric))
method(area, Circle) <- function(shape) pi * shape@r^2
area(Circle(r = 1))
method(area, Circle)

# An S4 class without an S4 method falls through to S7 dispatch,
# which finds the method for an S7 parent:
Shape <- new_class("Shape", abstract = TRUE)
S4_register(Shape)
method(area, Shape) <- function(shape) NA_real_
methods::setClass("Blob4", contains = "Shape")
area(methods::new("Blob4"))
