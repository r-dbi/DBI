# A connection class whose package imports no class from DBI.
# methods then keeps copies of DBI's class definitions in this namespace.

setClass(
  "CopyConnection",
  contains = "DBIConnection",
  slots = c(name = "character")
)
