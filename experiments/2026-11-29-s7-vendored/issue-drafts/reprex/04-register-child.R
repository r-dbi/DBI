library(S7)
packageVersion("S7")

Base <- new_class("Base", abstract = TRUE)
S4_register(Base)
Child <- new_class("Child", parent = Base)
S4_register(Child)
# Expected: "Child", invisibly

# So an S4 method for the abstract parent does not reach the child:
methods::setGeneric("g4", function(x) standardGeneric("g4"))
method(g4, Base) <- function(x) "S4 method for Base"
g4(Child())
# Expected: "S4 method for Base"
