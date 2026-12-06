#' @import DBI methods
NULL

#' Bar connection
#' @export
setClass("Bar", contains = "DBIConnection", slots = c(x = "numeric"))

#' Make a Bar
#' @export
make_bar <- function() new("Bar", x = 1)
