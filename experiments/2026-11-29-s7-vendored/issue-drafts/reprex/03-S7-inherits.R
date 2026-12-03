library(S7)
packageVersion("S7")

Base <- new_class("Base", abstract = TRUE)
S4_register(Base)
methods::setClass("Child4", contains = "Base")
x <- methods::new("Child4")

S7_inherits(x, Base)
# Expected: TRUE

# S4 and base R see the inheritance:
methods::is(x, "Base")
inherits(x, "Base")
