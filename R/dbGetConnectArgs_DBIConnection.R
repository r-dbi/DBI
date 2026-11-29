#' @rdname hidden_aliases
#' @usage NULL
dbGetConnectArgs_DBIConnection <- function(drv, eval = TRUE, ...) {
  conn_args <- get_dbi_state(drv)$conn_args
  if (is.null(conn_args)) {
    conn_args <- list()
  }
  if (isTRUE(eval)) {
    conn_args <- eval_connect_args(conn_args)
  }
  conn_args
}
#' @rdname hidden_aliases
#' @export
setMethod(
  "dbGetConnectArgs",
  signature("DBIConnection"),
  dbGetConnectArgs_DBIConnection
)
