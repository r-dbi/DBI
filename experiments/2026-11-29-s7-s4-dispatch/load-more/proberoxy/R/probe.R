# The classes and methods of probebackend, renamed so that both can be loaded together,
# defined when the namespace loads:
# .onLoad runs before methods::cacheMetaData(), before the exports are processed
# and before the namespace is sealed, so setClass() and setMethod() can still
# assign into it, and the class definitions are completed against the DBI
# that is loaded now, not the one the package was installed against.
#' Classes and methods of the backend
#'
#' Defined when the namespace loads, by `.onLoad`.
#'
#' @param where The namespace.
#' @name proberoxy-classes
#' @aliases ProbeLoadConnection-class ProbeLoadResult-class dbDisconnect,ProbeLoadConnection-method dbIsValid,ProbeLoadConnection-method dbSendQuery,ProbeLoadConnection,character-method dbFetch,ProbeLoadResult-method dbHasCompleted,ProbeLoadResult-method dbClearResult,ProbeLoadResult-method dbIsValid,ProbeLoadResult-method dbGetStatement,ProbeLoadResult-method
#' @exportClass ProbeLoadConnection ProbeLoadResult
#' @exportMethod dbDisconnect dbIsValid dbSendQuery dbFetch dbHasCompleted dbClearResult dbGetStatement
#' @importClassesFrom DBI DBIConnection DBIDriver DBIResult DBIObject
#' @importMethodsFrom DBI dbConnect dbDisconnect dbSendQuery dbFetch dbClearResult dbHasCompleted dbIsValid dbGetStatement
#' @importFrom methods new setClass setMethod slot is
#' @keywords internal
define_classes_and_methods <- function(where) {
  #' A driver class
  #'
  #' @export
  setClass("ProbeLoadDriver", contains = "DBIDriver", where = where)
  setClass(
    "ProbeLoadConnection",
    contains = "DBIConnection",
    slots = c(state = "environment"),
    where = where
  )
  setClass(
    "ProbeLoadResult",
    contains = "DBIResult",
    slots = c(
      conn = "ProbeLoadConnection",
      sql = "character",
      state = "environment"
    ),
    where = where
  )

  #' @rdname ProbeLoadDriver-class
  #' @export
  setMethod(
    "dbConnect",
    "ProbeLoadDriver",
    function(drv, ...) {
      state <- new.env()
      state$valid <- TRUE
      new("ProbeLoadConnection", state = state)
    },
    where = where
  )
  setMethod(
    "dbDisconnect",
    "ProbeLoadConnection",
    function(conn, ...) {
      conn@state$valid <- FALSE
      invisible(TRUE)
    },
    where = where
  )
  setMethod(
    "dbIsValid",
    "ProbeLoadConnection",
    function(dbObj, ...) dbObj@state$valid,
    where = where
  )
  setMethod(
    "dbSendQuery",
    c("ProbeLoadConnection", "character"),
    function(conn, statement, ...) {
      state <- new.env()
      state$done <- FALSE
      new("ProbeLoadResult", conn = conn, sql = statement, state = state)
    },
    where = where
  )
  setMethod(
    "dbFetch",
    "ProbeLoadResult",
    function(res, n = -1, ...) {
      res@state$done <- TRUE
      data.frame(a = 1L)
    },
    where = where
  )
  setMethod(
    "dbHasCompleted",
    "ProbeLoadResult",
    function(res, ...) res@state$done,
    where = where
  )
  setMethod(
    "dbClearResult",
    "ProbeLoadResult",
    function(res, ...) invisible(TRUE),
    where = where
  )
  setMethod(
    "dbIsValid",
    "ProbeLoadResult",
    function(dbObj, ...) TRUE,
    where = where
  )
  setMethod(
    "dbGetStatement",
    "ProbeLoadResult",
    function(res, ...) res@sql,
    where = where
  )
}

.onLoad <- function(libname, pkgname) {
  define_classes_and_methods(topenv())
}

#' Driver
#'
#' @return A driver.
#' @export
#' @examples
#' con <- DBI::dbConnect(Probe())
#' DBI::dbGetQuery(con, "SELECT 1")
#' DBI::dbDisconnect(con)
Probe <- function() new("ProbeLoadDriver")

#' Reads the DBI state of a connection in the three ways available
#'
#' @param con A connection.
#' @return A character vector.
#' @export
probe_dbi_state <- function(con) {
  try_ <- function(expr) {
    tryCatch(paste(deparse(expr), collapse = " "), error = function(e) {
      paste("error:", conditionMessage(e))
    })
  }
  c(
    attr = try_(attr(con, ".dbi", exact = TRUE)),
    at = try_(con@.dbi),
    slot = try_(slot(con, ".dbi"))
  )
}
