#' Create a connection to a DBMS
#'
#' Connect to a DBMS going through the appropriate authentication procedure.
#' Some implementations may allow you to have multiple connections open,
#' so you may invoke this function repeatedly assigning its output to different objects.
#' The authentication mechanism is left unspecified,
#' so check the documentation of individual drivers for details.
#' Use [dbCanConnect()] to check if a connection can be established.
#'
#' @template methods
#' @templateVar method_name dbConnect
#'
#' @inherit DBItest::spec_driver_connect return
#' @inheritSection DBItest::spec_driver_connect Specification
#'
#' @param drv An object that inherits from [DBI::DBIDriver][DBIDriver-class],
#'   or an existing [DBI::DBIConnection][DBIConnection-class] object (in order to clone an existing connection).
#' @param ... Authentication arguments needed by the DBMS instance;
#'   these typically include `user`, `password`, `host`, `port`, `dbname`, etc.
#'   For details see the appropriate `DBIDriver`.
#' @section State kept by DBI:
#' The `dbConnect()` generic keeps its `drv` argument as `drv`
#' in the `.dbi` slot of the returned connection, a named list.
#' For a [DBIConnector-class], this is the driver it wraps,
#' so that the connector's arguments, which may contain credentials,
#' are not kept in the connection.
#' For a connection, which creates a clone,
#' this is the driver kept in that connection, if any,
#' and otherwise what the backend's method stores, if anything.
#' The generic also keeps the arguments in `...`
#' that DBI itself needs, if any, under their own names.
#' For a [DBIConnector-class], these include the arguments it stores,
#' and arguments passed to `dbConnect()` win over them.
#' A DBI-level argument that the method has not forced
#' is evaluated by DBI after the method returns,
#' i.e., after the connection is open.
#' If its evaluation fails,
#' the argument is dropped silently
#' and `dbConnect()` still succeeds.
#' A method that forces all its arguments,
#' such as the one for a [DBIConnector-class],
#' lets such an error propagate.
#' Other arguments are neither evaluated nor kept.
#' All arguments are still passed on to the method.
#' Read the slot with `attr(con, ".dbi", exact = TRUE)`, not `con@.dbi`,
#' see [DBIConnection-class].
#'
#' @seealso [dbDisconnect()] to disconnect from a database.
#' @family DBIDriver generics
#' @family DBIConnector generics
#' @export
#' @examplesIf requireNamespace("RSQLite", quietly = TRUE)
#' # SQLite only needs a path to the database. (Here, ":memory:" is a special
#' # path that creates an in-memory database.) Other database drivers
#' # will require more details (like user, password, host, port, etc.)
#' con <- dbConnect(RSQLite::SQLite(), ":memory:")
#' con
#'
#' dbListTables(con)
#'
#' dbDisconnect(con)
#'
#' # Bad, for subtle reasons:
#' # This code fails when RSQLite isn't loaded yet,
#' # because dbConnect() doesn't know yet about RSQLite.
#' dbListTables(con <- dbConnect(RSQLite::SQLite(), ":memory:"))
setGeneric(
  "dbConnect",
  def = function(drv, ...) {
    otel_local_active_span("dbConnect", drv)
    con <- standardGeneric("dbConnect")
    set_dbi_state(con, c(dbi_connect_driver(drv), dbi_connect_args(...)))
  },
  valueClass = "DBIConnection"
)
