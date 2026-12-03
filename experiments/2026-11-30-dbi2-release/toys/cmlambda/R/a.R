#' @import DBI methods
NULL

#' Foo connection
#' @export
Foo <- setClass("Foo", contains = "DBIConnection", slots = c(x = "numeric"))

#' A generic
#' @param x An object.
#' @param ... Unused.
#' @export
setGeneric("cmGeneric", function(x, ...) standardGeneric("cmGeneric"))

#' @describeIn cmGeneric The method for Foo.
setMethod("cmGeneric", "Foo", function(x, ...) x@x)

#' Summary
#' @param object An object.
#' @param ... Unused.
#' @export
setGeneric("summary")
