# The classes and methods of probes7, defined when the namespace loads,
# so that they extend the S7 classes of the DBI loaded now,
# not copies of those of the DBI the package was installed against.
# The class objects are bound at top level and filled in by .onLoad,
# which runs before the namespace is sealed.
ProbeS7Driver <- NULL
ProbeS7Connection <- NULL
ProbeS7Result <- NULL

define_classes_and_methods <- function(where) {
  ProbeS7Driver <- new_class(
    "ProbeS7Driver",
    parent = DBIDriver,
    package = "probes7load"
  )
  ProbeS7Connection <- new_class(
    "ProbeS7Connection",
    parent = DBIConnection,
    properties = list(state = class_environment),
    package = "probes7load"
  )
  ProbeS7Result <- new_class(
    "ProbeS7Result",
    parent = DBIResult,
    properties = list(
      conn = ProbeS7Connection,
      sql = class_character,
      state = class_environment
    ),
    package = "probes7load"
  )
  assign("ProbeS7Driver", ProbeS7Driver, envir = where)
  assign("ProbeS7Connection", ProbeS7Connection, envir = where)
  assign("ProbeS7Result", ProbeS7Result, envir = where)
  S4_register(ProbeS7Driver, env = where)
  S4_register(ProbeS7Connection, env = where)
  S4_register(ProbeS7Result, env = where)

  # DBI's S7 generics, exported by DBI as S4 generics
  method(dbConnect, ProbeS7Driver) <- function(drv, ...) {
    state <- new.env()
    state$valid <- TRUE
    ProbeS7Connection(state = state)
  }
  method(dbDisconnect, ProbeS7Connection) <- function(conn, ...) {
    conn@state$valid <- FALSE
    invisible(TRUE)
  }

  # DBI's S4 generics
  method(dbIsValid, ProbeS7Connection) <- function(dbObj, ...) {
    dbObj@state$valid
  }
  method(dbSendQuery, list(ProbeS7Connection, class_character)) <- function(
    conn,
    statement,
    ...
  ) {
    state <- new.env()
    state$done <- FALSE
    ProbeS7Result(conn = conn, sql = statement, state = state)
  }
  method(dbFetch, list(ProbeS7Result, class_any)) <- function(
    res,
    n = -1,
    ...
  ) {
    res@state$done <- TRUE
    data.frame(a = 1L)
  }
  method(dbHasCompleted, ProbeS7Result) <- function(res, ...) res@state$done
  method(dbClearResult, ProbeS7Result) <- function(res, ...) invisible(TRUE)
  method(dbIsValid, ProbeS7Result) <- function(dbObj, ...) TRUE
  method(dbGetStatement, ProbeS7Result) <- function(res, ...) res@sql
}

.onLoad <- function(libname, pkgname) {
  define_classes_and_methods(topenv())
}

ProbeS7 <- function() ProbeS7Driver()
