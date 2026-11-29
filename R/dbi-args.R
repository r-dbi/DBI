# DBI-level arguments to dbConnect(), kept in the `.dbi` slot
# of the DBIConnection class.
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

# Called by the dbConnect() generic after the method has returned.
# Must never fail and must always return the connection object.
set_dbi_args <- function(con, ...) {
  tryCatch(
    {
      if (!isS4(con) || !is(con, "DBIConnection")) {
        return(con)
      }

      # Names only, without forcing any argument
      dots_names <- names(substitute(list(...)))[-1L]
      idx <- which(dots_names %in% dbi_connect_arg_names())
      if (length(idx) == 0L) {
        return(con)
      }

      captured <- list()
      for (i in idx) {
        # Forces only the i-th argument
        value <- tryCatch(
          list(eval(as.name(paste0("..", i)))),
          error = function(e) NULL
        )
        if (!is.null(value)) {
          captured[dots_names[[i]]] <- value
        }
      }
      if (length(captured) == 0L) {
        return(con)
      }

      dbi_args <- attr(con, ".dbi", exact = TRUE)
      if (!is.list(dbi_args)) {
        dbi_args <- list()
      }
      # `[<-` keeps NULL values and does not merge nested lists
      dbi_args[names(captured)] <- captured
      attr(con, ".dbi") <- dbi_args
      con
    },
    error = function(e) con
  )
}

# Reads a DBI-level setting for use in DBI's own methods.
dbi_setting <- function(con, name, default = NULL) {
  dbi_args <- attr(con, ".dbi", exact = TRUE)
  if (!is.list(dbi_args) || !(name %in% names(dbi_args))) {
    return(default)
  }
  dbi_args[[name]]
}
