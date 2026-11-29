#' @rdname hidden_aliases
#' @usage NULL
dbClearArrowChunk_DBIResultArrow <- function(res, chunk, ...) {
  invisible(TRUE)
}
#' @rdname hidden_aliases
#' @export
setMethod(
  "dbClearArrowChunk",
  signature("DBIResultArrow"),
  dbClearArrowChunk_DBIResultArrow
)
