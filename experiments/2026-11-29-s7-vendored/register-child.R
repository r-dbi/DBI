# S4_register() for a concrete S7 class whose parent is an abstract S7 class registered with S4,
# as an S7 backend's connection class extending DBI's abstract DBIConnection,
# then an S4 method registered for the abstract parent with `method<-`.
# Run with each S7: [R_LIBS=$WORK/lib/S7] Rscript register-child.R
library(S7)
cat("S7", format(packageVersion("S7")), "\n")
Base <- new_class("Base", abstract = TRUE)
S4_register(Base)
Child <- new_class("Child", parent = Base)
cat(
  "S4_register(Child):",
  tryCatch(S4_register(Child), error = function(e) {
    paste("error:", conditionMessage(e))
  }),
  "\n"
)
invisible(setGeneric("g4", function(x) standardGeneric("g4")))
method(g4, Base) <- function(x) "S4 method for Base"
cat(
  "g4(Child()):",
  tryCatch(g4(Child()), error = function(e) {
    paste("error:", conditionMessage(e))
  }),
  "\n"
)
