# Per-connection state that DBI keeps in the `.dbi_state` slot
# of the DBIConnection class.
# The slot is accessed with attr() and never with `@`,
# because objects created by a backend that was installed
# against an older version of DBI, or deserialized from it,
# lack the slot.
# The prototype is emptyenv(), so that an object created with new()
# shares no mutable state with other objects of its class.

get_dbi_state <- function(con) {
  state <- attr(con, ".dbi_state", exact = TRUE)
  if (!is.environment(state) || identical(state, emptyenv())) {
    return(NULL)
  }
  state
}

# Called by the dbConnect() generic after the method has returned.
# Must never fail and must always return the connection object.
set_connect_args <- function(con, drv, ...) {
  tryCatch(
    {
      if (!isS4(con) || !is(con, "DBIConnection")) {
        return(con)
      }

      conn_args <- tryCatch(list(...), error = function(e) NULL)
      if (is.null(conn_args)) {
        return(con)
      }

      if (is(drv, "DBIConnector")) {
        conn_args <- merge_connector_args(drv, conn_args, eval = FALSE)
        conn_args$drv <- NULL
      }

      # Always a fresh environment:
      # a wrapper created with new("Wrapper", inner_con)
      # shares the environment of the inner connection.
      old_state <- get_dbi_state(con)
      state <- new.env(parent = emptyenv())
      if (!is.null(old_state)) {
        for (name in ls(old_state, all.names = TRUE)) {
          assign(name, get(name, envir = old_state), envir = state)
        }
      }
      state$conn_args <- conn_args
      attr(con, ".dbi_state") <- state
      con
    },
    error = function(e) con
  )
}

eval_connect_args <- function(conn_args) {
  lapply(conn_args, function(x) {
    if (is.function(x)) x() else x
  })
}
