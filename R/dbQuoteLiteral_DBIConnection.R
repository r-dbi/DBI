#' @rdname hidden_aliases
#' @usage NULL
dbQuoteLiteral_DBIConnection <- function(conn, x, ...) {
  # Switchpatching to avoid ambiguous S4 dispatch,
  # so that our method is used only if no alternatives are available.

  if (is(x, "SQL")) {
    return(x)
  }

  if (is.factor(x)) {
    return(dbQuoteString(conn, keep_names(as.character(x), x)))
  }

  if (is.character(x)) {
    return(dbQuoteString(conn, x))
  }

  if (inherits(x, "POSIXt")) {
    return(dbQuoteString(
      conn,
      keep_names(strftime(as.POSIXct(x), "%Y-%m-%d %H:%M:%S%z"), x)
    ))
  }

  if (inherits(x, "Date")) {
    return(dbQuoteString(conn, keep_names(as.character(x), x)))
  }

  if (inherits(x, "difftime")) {
    return(dbQuoteString(conn, keep_names(format_hms(x), x)))
  }

  if (is.list(x)) {
    blob_data <- vapply(
      x,
      function(x) {
        if (is.null(x)) {
          "NULL"
        } else if (is.raw(x)) {
          paste0("X'", paste(format(x), collapse = ""), "'")
        } else {
          stop("Lists must contain raw vectors or NULL", call. = FALSE)
        }
      },
      character(1)
    )
    return(SQL(blob_data, names = names(x)))
  }

  out <- x
  if (is.logical(out)) {
    out <- as.numeric(out)
  }

  out <- as.character(out)
  out[is.na(out)] <- "NULL"
  SQL(out, names = names(x))
}

# Coercion to character drops the names of some classes, such as factors.
keep_names <- function(out, x) {
  names(out) <- names(x)
  out
}
#' @rdname hidden_aliases
#' @export
setMethod(
  "dbQuoteLiteral",
  signature("DBIConnection"),
  dbQuoteLiteral_DBIConnection
)
