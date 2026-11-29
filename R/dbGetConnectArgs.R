#' Get connection arguments
#'
#' Returns the arguments stored in a [DBIConnector-class] object for inspection,
#' optionally evaluating them.
#' This function is called by [dbConnect()] and usually does not need to be called directly.
#'
#' For a [DBIConnection-class] object, returns the arguments
#' that were passed in `...` to the [dbConnect()] call that created it,
#' see the "Stored arguments" section there.
#' The driver is not included.
#' An empty list is returned for connection objects
#' that were not created by [dbConnect()],
#' or by a version of DBI that did not record the arguments.
#'
#' @template methods
#' @templateVar method_name dbGetConnectArgs
#'
#' @param drv An object inheriting from [DBIConnector-class]
#'   or [DBIConnection-class].
#' @param eval Set to `FALSE` to return the functions that generate the argument instead of evaluating them.
#' @param ... Other arguments passed on to methods. Not otherwise used.
#' @family DBIConnector generics
#' @examplesIf requireNamespace("RSQLite", quietly = TRUE)
#' cnr <- new("DBIConnector",
#'   .drv = RSQLite::SQLite(),
#'   .conn_args = list(dbname = ":memory:", password = function() "supersecret")
#' )
#' dbGetConnectArgs(cnr)
#' dbGetConnectArgs(cnr, eval = FALSE)
#'
#' con <- dbConnect(cnr, extended_types = TRUE)
#' dbGetConnectArgs(con)
#' dbGetConnectArgs(con, eval = FALSE)
#' dbDisconnect(con)
#' @export
setGeneric(
  "dbGetConnectArgs",
  def = function(drv, eval = TRUE, ...) standardGeneric("dbGetConnectArgs"),
  valueClass = "list"
)
