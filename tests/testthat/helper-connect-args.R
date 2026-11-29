# Test backend for the arguments that dbConnect() stores in the connection
ArgsDriver <- setClass(
  "ArgsDriver",
  contains = "DBIDriver",
  slots = c(kind = "character"),
  prototype = prototype(kind = "slots")
)
ArgsConnection <- setClass(
  "ArgsConnection",
  contains = "DBIConnection",
  slots = c(dbname = "character")
)
ArgsRefConnection <- setRefClass(
  "ArgsRefConnection",
  contains = "DBIConnection",
  fields = list(dbname = "character")
)
setMethod("dbConnect", "ArgsDriver", function(drv, dbname = "", ...) {
  switch(
    drv@kind,
    slots = ArgsConnection(dbname = dbname),
    ref = ArgsRefConnection$new(dbname = dbname),
    # Simulates a backend installed against a version of DBI
    # whose DBIConnection class has no .dbi_state slot
    noslot = {
      con <- ArgsConnection(dbname = dbname)
      attr(con, ".dbi_state") <- NULL
      con
    }
  )
})
