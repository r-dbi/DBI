#' @rdname hidden_aliases
#' @usage NULL
dbConnect_DBIConnector <- function(drv, ...) {
  all_args <- merge_connector_args(drv, list(...), eval = TRUE)
  do.call(dbConnect, all_args)
}
#' @rdname hidden_aliases
#' @export
setMethod("dbConnect", signature("DBIConnector"), dbConnect_DBIConnector)

merge_connector_args <- function(drv, dots_args, eval) {
  has_name <- names2(dots_args) != ""

  # Unnamed dots come first (they are not picked up by modifyList())
  unnamed_dots <- dots_args[!has_name]

  # Named dots come last, an extra drv argument is erased silently
  named_dots <- dots_args[has_name]
  named_dots$drv <- NULL

  # Named dots are supplemented with connector args
  extra_args <- utils::modifyList(
    dbGetConnectArgs(drv, eval = eval),
    named_dots
  )

  c(
    list(drv = drv@.drv),
    unnamed_dots,
    extra_args
  )
}
