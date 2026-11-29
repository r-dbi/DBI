#' Release a chunk fetched with dbFetchArrowChunk()
#'
#' @description
#' `r lifecycle::badge('experimental')`
#'
#' Signal that a chunk returned by [dbFetchArrowChunk()] is no longer needed,
#' so that the backend can free the memory it holds.
#' Calling this function is optional:
#' a chunk that is not cleared is released by the garbage collector.
#' Use it when memory is tight and chunks are large.
#'
#' @details
#' The chunk returned by [dbFetchArrowChunk()] is owned by the caller.
#' It remains valid until it is garbage collected or passed to
#' `dbClearArrowChunk()`, even after further chunks have been fetched
#' and after the result set has been cleared with [dbClearResult()].
#'
#' After `dbClearArrowChunk()` returns, the chunk must not be used again:
#' its buffers may have been released.
#' The result set is unaffected,
#' further chunks can be fetched with [dbFetchArrowChunk()].
#' Clearing a chunk that has already been cleared is harmless.
#' `dbClearArrowChunk()` can also be called after [dbClearResult()].
#'
#' The default method does nothing and returns `TRUE` invisibly,
#' so that backends are not required to implement it.
#' Backends that hand out memory they manage themselves
#' can override it to release that memory early.
#'
#' @template methods
#' @templateVar method_name dbClearArrowChunk
#'
#' @return `dbClearArrowChunk()` returns `TRUE`, invisibly.
#'
#' @param res An object inheriting from [DBI::DBIResultArrow][DBIResultArrow-class], created by [dbSendQueryArrow()].
#' @param chunk A chunk returned by [dbFetchArrowChunk()] for `res`.
#' @param ... Other arguments passed on to methods.
#' @family DBIResultArrow generics
#' @family data retrieval generics
#' @export
#' @examplesIf requireNamespace("RSQLite", quietly = TRUE) && requireNamespace("nanoarrow", quietly = TRUE)
#' con <- dbConnect(RSQLite::SQLite(), ":memory:")
#'
#' dbWriteTable(con, "mtcars", mtcars)
#'
#' rs <- dbSendQueryArrow(con, "SELECT * FROM mtcars WHERE cyl = 4")
#' while (!dbHasCompleted(rs)) {
#'   chunk <- dbFetchArrowChunk(rs)
#'   print(nrow(as.data.frame(chunk)))
#'   dbClearArrowChunk(rs, chunk)
#' }
#' dbClearResult(rs)
#'
#' dbDisconnect(con)
setGeneric("dbClearArrowChunk", def = function(res, chunk, ...) {
  standardGeneric("dbClearArrowChunk")
})
