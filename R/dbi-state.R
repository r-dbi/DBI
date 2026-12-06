# State that DBI keeps in the `.dbi` slot
# of the DBIConnection, DBIResult and DBIResultArrow classes:
# the driver in each connection, the connection in each result,
# and the DBI-level arguments to dbConnect().
# The slot is accessed with attr() and never with `@`,
# because objects created by a backend that was installed
# against an older version of DBI, or deserialized from it,
# lack the slot.

# The names of the arguments to dbConnect() that DBI itself needs.
# Future DBI-level settings, such as lazy Arrow fetching (#783),
# are added here.
# Only these arguments are evaluated and kept, all others are left alone.
dbi_connect_arg_names <- function() {
  character()
}

# Called by the dbConnect() generic with its `drv` argument.
# Returns the driver to keep as a named list.
# A connection created from a connector keeps the driver that the connector wraps,
# so that the connector's arguments, which may contain credentials,
# are not copied into connections and results.
# The outermost dbConnect() call wins,
# so the call with the connector must unwrap it.
# A clone, created from a connection, keeps the driver of the original connection,
# so that it does not keep the original connection alive.
# Must never fail.
dbi_connect_driver <- function(drv) {
  # The unwrapped value may be a connector or a connection again,
  # if `.drv` was set to one, so unwrap repeatedly, up to a small depth.
  # Whatever is still wrapped after that is not kept.
  for (i in 1:5) {
    if (inherits(drv, "DBIConnector")) {
      # attr() does not fail, unlike `@` for an object without the slot
      drv <- attr(drv, ".drv", exact = TRUE)
    } else if (inherits(drv, "DBIConnection")) {
      drv <- dbi_driver(drv)
    } else {
      return(list(drv = drv))
    }
    if (is.null(drv)) {
      return(list())
    }
  }
  list()
}

# Called by the dbConnect() generic with its `...`.
# Returns the DBI-level arguments as a named list.
# Must never fail.
dbi_connect_args <- function(...) {
  tryCatch(
    {
      # Names only, without forcing any argument
      dots_names <- ...names()
      # `drv` and `conn` are kept by DBI itself and must not be overwritten
      idx <- which(
        dots_names %in% setdiff(dbi_connect_arg_names(), c("drv", "conn"))
      )

      captured <- list()
      for (i in idx) {
        # Forces only the i-th argument
        value <- tryCatch(list(...elt(i)), error = function(e) NULL)
        if (!is.null(value)) {
          captured[dots_names[[i]]] <- value
        }
      }
      captured
    },
    error = function(e) list()
  )
}

# Called by the generics that create connections and results
# after the method has returned, once per call, so it must be cheap.
# Merges the named list `values` into the `.dbi` slot of `obj`.
# Must never fail and must always return `obj`.
set_dbi_state <- function(obj, values) {
  # Neither isS4() nor inherits() fails, and inherits() is much faster than is()
  if (
    !isS4(obj) ||
      !inherits(obj, c("DBIConnection", "DBIResult", "DBIResultArrow")) ||
      length(values) == 0L
  ) {
    return(obj)
  }

  state <- attr(obj, ".dbi", exact = TRUE)
  # A classed list would dispatch on `[` below, and that can fail
  if (is.object(state)) {
    state <- unclass(state)
  }
  # Nothing to do if the values are stored already,
  # as for the result of the default dbSendStatement() method,
  # which calls dbSendQuery().
  # identical() is fast for the same object
  if (is.list(state) && identical(state[names(values)], values)) {
    return(obj)
  }

  tryCatch(
    {
      attr(obj, ".dbi") <- merge_dbi_state(state, values)
      obj
    },
    error = function(e) obj
  )
}

merge_dbi_state <- function(state, values) {
  if (!is.list(state)) {
    state <- list()
  }
  # `[<-` keeps NULL values and does not merge nested lists
  state[names(values)] <- values
  state
}

# Reads a value kept by DBI for use in DBI's own methods.
dbi_setting <- function(obj, name, default = NULL) {
  state <- attr(obj, ".dbi", exact = TRUE)
  if (!is.list(state) || !(name %in% names(state))) {
    return(default)
  }
  state[[name]]
}

# The `drv` argument to the dbConnect() call that created the connection,
# or NULL
dbi_driver <- function(con) {
  dbi_setting(con, "drv")
}

# The connection that created the result, or NULL
dbi_connection <- function(res) {
  dbi_setting(res, "conn")
}
