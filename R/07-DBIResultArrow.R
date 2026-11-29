#' DBIResultArrow class
#'
#' @description
#' `r lifecycle::badge('experimental')`
#'
#' This virtual class describes the result and state of execution of a DBMS statement (any statement, query or non-query)
#' for returning data as an Arrow object.
#'
#' @section Implementation notes:
#' Individual drivers are free to allow single or multiple active results per connection.
#'
#' The default show method displays a summary of the query using other DBI generics.
#'
#' The `.dbi` slot, a named list, is reserved for DBI.
#' [dbSendQueryArrow()] keeps the connection there as `conn`.
#' Backends must not write to it.
#' Read it with `attr(res, ".dbi", exact = TRUE)`, not `res@.dbi`,
#' because objects from a backend installed against an older version of DBI,
#' or deserialized from one, lack the slot.
#' For such an object, `attr()` returns `NULL` when DBI has stored nothing,
#' for instance if it was not created through DBI's generics
#' or was deserialized from an older version of DBI.
#'
#' The default method of [dbSendQueryArrow()] wraps a [DBIResult-class] object,
#' and both keep the connection.
#'
#' @name DBIResultArrow-class
#' @docType class
#' @family DBI classes
#' @family DBIResultArrow generics
#' @export
setClass(
  "DBIResultArrow",
  slots = c(.dbi = "list"),
  prototype = prototype(.dbi = list()),
  contains = c("DBIObject", "VIRTUAL")
)

#' @rdname DBIResultArrow-class
#' @export
setClass(
  "DBIResultArrowDefault",
  contains = "DBIResultArrow",
  slots = list(
    result = "DBIResult"
  )
)
