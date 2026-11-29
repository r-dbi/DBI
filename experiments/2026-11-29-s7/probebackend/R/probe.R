setClass("ProbeDriver", contains = "DBIDriver")
setClass(
  "ProbeConnection",
  contains = "DBIConnection",
  slots = c(state = "environment")
)
setClass(
  "ProbeResult",
  contains = "DBIResult",
  slots = c(conn = "ProbeConnection", sql = "character", state = "environment")
)

Probe <- function() new("ProbeDriver")

setMethod("dbConnect", "ProbeDriver", function(drv, ...) {
  state <- new.env()
  state$valid <- TRUE
  new("ProbeConnection", state = state)
})

setMethod("dbDisconnect", "ProbeConnection", function(conn, ...) {
  conn@state$valid <- FALSE
  invisible(TRUE)
})

setMethod("dbIsValid", "ProbeConnection", function(dbObj, ...) {
  dbObj@state$valid
})

setMethod(
  "dbSendQuery",
  c("ProbeConnection", "character"),
  function(conn, statement, ...) {
    state <- new.env()
    state$done <- FALSE
    new("ProbeResult", conn = conn, sql = statement, state = state)
  }
)

setMethod("dbFetch", "ProbeResult", function(res, n = -1, ...) {
  res@state$done <- TRUE
  data.frame(a = 1L)
})

setMethod("dbHasCompleted", "ProbeResult", function(res, ...) res@state$done)
setMethod("dbClearResult", "ProbeResult", function(res, ...) invisible(TRUE))
setMethod("dbIsValid", "ProbeResult", function(dbObj, ...) TRUE)
setMethod("dbGetStatement", "ProbeResult", function(res, ...) res@sql)

# Reads the DBI state of a connection in the three ways available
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
