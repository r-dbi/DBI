# Test backend for the state that DBI keeps in the `.dbi` slot
# of connections and results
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
    arrow = ArgsArrowConnection(dbname = dbname),
    # Simulates a backend installed against a version of DBI
    # whose DBIConnection class has no .dbi slot
    noslot = {
      con <- ArgsConnection(dbname = dbname)
      attr(con, ".dbi") <- NULL
      con
    }
  )
})

# Results of the test backend, for the connection that DBI keeps in them
ArgsResult <- setClass(
  "ArgsResult",
  contains = "DBIResult",
  slots = c(statement = "character")
)
ArgsResultArrow <- setClass(
  "ArgsResultArrow",
  contains = "DBIResultArrow",
  slots = c(statement = "character")
)
# A connection whose backend implements dbSendQueryArrow() itself
ArgsArrowConnection <- setClass(
  "ArgsArrowConnection",
  contains = "ArgsConnection"
)

args_result <- function(conn, statement, ...) {
  res <- ArgsResult(statement = statement)
  # Simulates a backend installed against a version of DBI
  # whose DBIResult class has no .dbi slot
  if (identical(conn@dbname, "noslot")) {
    attr(res, ".dbi") <- NULL
  }
  res
}
setMethod("dbSendQuery", c("ArgsConnection", "character"), args_result)
setMethod("dbSendStatement", c("ArgsConnection", "character"), args_result)
setMethod(
  "dbSendQueryArrow",
  "ArgsArrowConnection",
  function(conn, statement, ...) {
    ArgsResultArrow(statement = statement)
  }
)

# Clones a connection, as a backend's dbConnect() method for its connection class
setMethod("dbConnect", "ArgsConnection", function(drv, ...) {
  ArgsConnection(dbname = drv@dbname)
})
