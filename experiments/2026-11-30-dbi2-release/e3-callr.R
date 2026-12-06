# A callr worker whose library path holds a stale RSQLite, started from a session whose RSQLite is converted,
# as parallel or callr workers, or an renv library, may see other packages than their parent.
# Run as: R_LIBS=<converted>:... Rscript e3-callr.R <library path of the worker, separated by ":">
suppressPackageStartupMessages(library(DBI))
con <- dbConnect(RSQLite::SQLite(), ":memory:")
cat(
  "parent: DBI",
  format(packageVersion("DBI")),
  "; RSQLite from",
  basename(dirname(find.package("RSQLite"))),
  "; connects\n"
)
work <- function() {
  con <- DBI::dbConnect(RSQLite::SQLite(), ":memory:")
  paste("connects, RSQLite from", basename(dirname(find.package("RSQLite"))))
}
for (lp in list(.libPaths(), strsplit(commandArgs(TRUE)[[1]], ":")[[1]])) {
  res <- tryCatch(
    callr::r(work, libpath = lp),
    error = function(e) {
      paste(
        "error in the worker:",
        sub("\n.*", "", conditionMessage(e$parent %||% e))
      )
    }
  )
  cat("worker with", basename(lp[[1]]), "first:", res, "\n")
}
