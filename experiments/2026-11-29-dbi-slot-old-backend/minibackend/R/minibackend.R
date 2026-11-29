# A minimal DBI backend without a database.
# The connection keeps its state in an environment, so that it survives saveRDS().
# A query returns a one-row data frame that echoes the statement.

setClass("MiniDriver", contains = "DBIDriver")

setClass(
  "MiniConnection",
  contains = "DBIConnection",
  slots = c(name = "character", state = "environment")
)

setClass(
  "MiniResult",
  contains = "DBIResult",
  slots = c(
    conn = "MiniConnection",
    statement = "character",
    state = "environment"
  )
)

setMethod("initialize", "MiniConnection", function(.Object, ...) {
  .Object <- callNextMethod(.Object, ...)
  validObject(.Object)
  .Object
})

mini <- function() {
  new("MiniDriver")
}

setMethod("dbConnect", "MiniDriver", function(drv, name = "mini", ...) {
  state <- new.env(parent = emptyenv())
  state$open <- TRUE
  new("MiniConnection", name = name, state = state)
})

setMethod("dbDisconnect", "MiniConnection", function(conn, ...) {
  conn@state$open <- FALSE
  invisible(TRUE)
})

setMethod(
  "dbSendQuery",
  c("MiniConnection", "character"),
  function(conn, statement, ...) {
    if (!isTRUE(conn@state$open)) {
      stop("Connection closed.", call. = FALSE)
    }
    state <- new.env(parent = emptyenv())
    state$done <- FALSE
    new("MiniResult", conn = conn, statement = statement, state = state)
  }
)

setMethod("dbFetch", "MiniResult", function(res, n = -1, ...) {
  res@state$done <- TRUE
  data.frame(statement = res@statement)
})

setMethod("dbHasCompleted", "MiniResult", function(res, ...) {
  res@state$done
})

setMethod("dbClearResult", "MiniResult", function(res, ...) {
  invisible(TRUE)
})
