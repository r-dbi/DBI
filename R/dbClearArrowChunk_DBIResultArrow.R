#' @rdname hidden_aliases
#' @usage NULL
dbClearArrowChunk_DBIResultArrow <- function(res, chunk, ...) {
  if (missing(chunk)) {
    stop("`chunk` is missing, with no default.", call. = FALSE)
  }
  if (inherits(chunk, "nanoarrow_array")) {
    # Releasing an already released array is a no-op.
    # Columns of a struct array are moved out by as.data.frame(),
    # see https://github.com/apache/arrow-nanoarrow/issues/1043
    nanoarrow::nanoarrow_pointer_release(chunk)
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
