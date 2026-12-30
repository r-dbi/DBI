#' Disconnect (close) a connection
#'
#' This closes the connection, discards all pending work, and frees resources (e.g., memory, sockets).
#'
#' @template methods
#' @templateVar method_name dbDisconnect
#'
#' @inherit DBItest::spec_connection_disconnect return
#' @inheritSection DBItest::spec_connection_disconnect Failure modes
#'
#' @section Connection lifetime in packages:
#' For a short-lived connection opened inside a function, use
#' [on.exit()] so it is disconnected even if the function exits with an
#' error. [`withr::defer()`](https://withr.r-lib.org/reference/defer.html) is
#' an alternative when using the withr package. For applications that need to
#' reuse connections, consider delegating their lifetime to the
#' [pool package](https://rstudio.github.io/pool/), which provides
#' [`pool::dbPool()`](https://rstudio.github.io/pool/reference/dbPool.html).
#'
#' A package that manages a singleton connection can keep it in a
#' package-level environment and register a finalizer that closes over the
#' connection. Because that environment stays reachable while the package is
#' loaded, the finalizer does not run during normal operation. Set
#' `onexit = TRUE` to run it when R exits, and also disconnect the connection
#' from the package's `.onUnload()` hook. Before disconnecting, check
#' [dbIsValid()] because callers may already have closed the connection. The
#' finalizer pattern is exercised in the package tests.
#'
#' @inheritParams dbGetQuery
#' @family DBIConnection generics
#' @export
#' @examplesIf requireNamespace("RSQLite", quietly = TRUE)
#' con <- dbConnect(RSQLite::SQLite(), ":memory:")
#' dbDisconnect(con)
#'
#' with_db <- function() {
#'   con <- dbConnect(RSQLite::SQLite(), ":memory:")
#'   on.exit(dbDisconnect(con))
#'   dbGetQuery(con, "SELECT 1")
#' }
#' with_db()
#'
#' # In a package, keep a singleton connection reachable until shutdown.
#' .db_env <- new.env(parent = emptyenv())
#' .db_con <- function() {
#'   has_connection <- exists("con", .db_env, inherits = FALSE)
#'   if (has_connection && dbIsValid(.db_env$con)) {
#'     return(.db_env$con)
#'   }
#'   con <- dbConnect(RSQLite::SQLite(), ":memory:")
#'   reg.finalizer(
#'     .db_env,
#'     function(env) {
#'       if (dbIsValid(con)) dbDisconnect(con)
#'     },
#'     onexit = TRUE
#'   )
#'   .db_env$con <- con
#'   con
#' }
#' .onUnload <- function(libpath) {
#'   has_connection <- exists("con", .db_env, inherits = FALSE)
#'   if (has_connection && dbIsValid(.db_env$con)) {
#'     dbDisconnect(.db_env$con)
#'   }
#' }
#' con <- .db_con()
#' .onUnload("")
#' stopifnot(!dbIsValid(con))
setGeneric("dbDisconnect", def = function(conn, ...) {
  otel_local_active_span("dbDisconnect", conn)
  standardGeneric("dbDisconnect")
})
