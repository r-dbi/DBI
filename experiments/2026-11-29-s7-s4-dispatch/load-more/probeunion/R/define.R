# Classes, class unions, a registered S3 class, a generic and methods,
# all defined by define(), which .onLoad calls (or the top level, in probeuniontop).
define <- function(where) {
  setOldClass(c("probe_s3", "list"), where = where)
  setClass(
    "ProbeUConnection",
    contains = "DBIConnection",
    slots = c(flag = "logical"),
    prototype = list(flag = TRUE),
    where = where
  )
  setValidity(
    "ProbeUConnection",
    function(object) {
      if (length(object@flag) != 1) "flag must have length 1" else TRUE
    },
    where = where
  )
  # A union with the backend's own class
  setClassUnion(
    "ProbeUConnOrNULL",
    c("ProbeUConnection", "NULL"),
    where = where
  )
  # A union of DBI's classes
  setClassUnion(
    "ProbeDBIConnOrResult",
    c("DBIConnection", "DBIResult"),
    where = where
  )
  setGeneric(
    "probe_kind",
    function(x) standardGeneric("probe_kind"),
    where = where
  )
  setMethod(
    "probe_kind",
    "ProbeUConnOrNULL",
    function(x) "method for ProbeUConnOrNULL",
    where = where
  )
  setMethod(
    "probe_kind",
    "ProbeDBIConnOrResult",
    function(x) "method for ProbeDBIConnOrResult",
    where = where
  )
  setMethod(
    "probe_kind",
    "probe_s3",
    function(x) "method for probe_s3",
    where = where
  )
  setMethod(
    "dbIsValid",
    "probe_s3",
    function(dbObj, ...) TRUE,
    where = where
  )
}

new_conn <- function() new("ProbeUConnection")
new_s3 <- function() structure(list(), class = c("probe_s3", "list"))
