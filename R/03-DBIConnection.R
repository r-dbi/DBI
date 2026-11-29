#' DBIConnection class
#'
#' This virtual class encapsulates the connection to a DBMS,
#' and it provides access to dynamic queries, result sets, DBMS session management (transactions), etc.
#'
#' @section Implementation note:
#' Individual drivers are free to implement single or multiple simultaneous connections.
#'
#' The `.dbi` slot, a named list, is reserved for DBI.
#' [dbConnect()] keeps its `drv` argument there as `drv`,
#' and the DBI-level arguments under their own names.
#' See [dbConnect()] for what is kept
#' if it is called with a connector or with a connection.
#' Backends must not write to it.
#' Read it with `attr(con, ".dbi", exact = TRUE)`, not `con@.dbi`,
#' because objects from a backend installed against an older version of DBI,
#' or deserialized from one, lack the slot.
#' For such an object, `attr()` returns `NULL` when DBI has stored nothing,
#' for instance if it was not created through DBI's generics
#' or was deserialized from an older version of DBI.
#'
#' @docType class
#' @name DBIConnection-class
#' @family DBI classes
#' @family DBIConnection generics
#' @examplesIf requireNamespace("RSQLite", quietly = TRUE)
#' con <- dbConnect(RSQLite::SQLite(), ":memory:")
#' con
#' dbDisconnect(con)
#' \dontrun{
#' con <- dbConnect(RPostgreSQL::PostgreSQL(), "username", "password")
#' con
#' dbDisconnect(con)
#' }
#' @export
setClass(
  "DBIConnection",
  slots = c(.dbi = "list"),
  prototype = prototype(.dbi = list()),
  contains = c("DBIObject", "VIRTUAL")
)

show_connection <- function(object) {
  cat("<", is(object)[1], ">\n", sep = "")
  if (!dbIsValid(object)) {
    cat("  DISCONNECTED\n")
  }
}

list_fields <- function(conn, name) {
  rs <- dbSendQuery(
    conn,
    paste(
      "SELECT * FROM ",
      dbQuoteIdentifier(conn, name),
      "LIMIT 0"
    )
  )
  on.exit(dbClearResult(rs))

  names(dbFetch(rs, n = 0, row.names = FALSE))
}
