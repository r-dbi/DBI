#' @rdname hidden_aliases
#' @usage NULL
dbClearArrowChunk_DBIResultArrow <- function(res, chunk, ...) {
  if (missing(chunk)) {
    stop("`chunk` is missing, with no default.", call. = FALSE)
  }
  invisible(TRUE)
}
#' @rdname hidden_aliases
#' @export
setMethod(
  "dbClearArrowChunk",
  signature("DBIResultArrow"),
  dbClearArrowChunk_DBIResultArrow
)
