# Runs a test suite of S7 against whichever S7 comes first on the library path.
# Run as: [R_LIBS=$WORK/lib/S7] Rscript s7-tests.R <path to tests/testthat of S7 1.0.0>
library(testthat)
library(S7)
cat("S7", format(packageVersion("S7")), "\n")
Sys.setenv(NOT_CRAN = "true")
res <- as.data.frame(test_dir(
  commandArgs(TRUE)[[1]],
  package = "S7",
  load_package = "installed",
  reporter = "silent",
  stop_on_failure = FALSE
))
cat(
  "files:",
  length(unique(res$file)),
  "tests:",
  nrow(res),
  "failed:",
  sum(res$failed),
  "errors:",
  sum(res$error),
  "skipped:",
  sum(res$skipped),
  "passed expectations:",
  sum(res$passed),
  "\n"
)
bad <- res[res$failed > 0 | res$error, c("file", "test")]
if (nrow(bad) > 0) {
  print(bad, row.names = FALSE)
}
