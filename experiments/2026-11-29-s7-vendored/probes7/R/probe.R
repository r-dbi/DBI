# S7 classes extending DBI's S7 base classes.
# They are registered with S4 so that methods for DBI's S4 generics can be registered for them.
ProbeS7Driver <- new_class("ProbeS7Driver", parent = DBIDriver)
ProbeS7Connection <- new_class(
  "ProbeS7Connection",
  parent = DBIConnection,
  properties = list(state = class_environment)
)
ProbeS7Result <- new_class(
  "ProbeS7Result",
  parent = DBIResult,
  properties = list(
    conn = ProbeS7Connection,
    sql = class_character,
    state = class_environment
  )
)
S4_register(ProbeS7Driver)
S4_register(ProbeS7Connection)
S4_register(ProbeS7Result)

ProbeS7 <- function() ProbeS7Driver()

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

method(dbFetch, list(ProbeS7Result, class_any)) <- function(res, n = -1, ...) {
  res@state$done <- TRUE
  data.frame(a = 1L)
}

method(dbHasCompleted, ProbeS7Result) <- function(res, ...) res@state$done
method(dbClearResult, ProbeS7Result) <- function(res, ...) invisible(TRUE)
method(dbIsValid, ProbeS7Result) <- function(dbObj, ...) TRUE
method(dbGetStatement, ProbeS7Result) <- function(res, ...) res@sql

.onLoad <- function(libname, pkgname) {
  S7_on_load()
}

S7_on_build()
