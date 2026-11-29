# A connection class whose package does not import DBI's classes.
# methods then keeps copies of DBI's class definitions in this namespace.

setClass(
  "CopyConnection",
  contains = "DBIConnection",
  slots = c(name = "character")
)
