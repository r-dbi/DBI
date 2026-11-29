#' DBIConnection class
#'
#' This virtual class encapsulates the connection to a DBMS,
#' and it provides access to dynamic queries, result sets, DBMS session management (transactions), etc.
#'
#' @section Implementation note:
#' Individual drivers are free to implement single or multiple simultaneous connections.
#'
#' The `.dbi_state` slot is reserved for DBI.
#' [dbConnect()] fills it with a fresh environment
#' that holds the arguments of the call, see [dbGetConnectArgs()].
#' Backends never need to set or read it.
#' The classes of a backend that was installed against an older version of DBI
#' lack the slot, as do objects deserialized from such a version.
#' DBI therefore reads and writes it with [attr()] and never with `@`.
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
  slots = c(.dbi_state = "environment"),
  prototype = prototype(.dbi_state = emptyenv()),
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
