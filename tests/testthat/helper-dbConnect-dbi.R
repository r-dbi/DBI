# Test backend for the DBI-level arguments that dbConnect() keeps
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
setMethod("dbConnect", "ArgsDriver", function(drv, dbname = "", ...) {
  switch(
    drv@kind,
    slots = ArgsConnection(dbname = dbname),
    # Simulates a backend installed against a version of DBI
    # whose DBIConnection class has no .dbi slot
    noslot = {
      con <- ArgsConnection(dbname = dbname)
      attr(con, ".dbi") <- NULL
      con
    }
  )
})
