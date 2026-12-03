# Runs the test suite of a package from its source tree against the installed copies of it and DBI
# that come first on the library path.
# Run as: NOT_CRAN=true R_LIBS=... Rscript run-tests.R <package> <path to its source tree>
pkg <- commandArgs(TRUE)[[1]]
src <- commandArgs(TRUE)[[2]]
cat(pkg, format(packageVersion(pkg)), "from", find.package(pkg), "\n")
cat(
  "DBI from",
  find.package("DBI"),
  "; DBItest",
  format(packageVersion("DBItest")),
  "\n"
)
library(testthat)
res <- as.data.frame(test_dir(
  file.path(src, "tests", "testthat"),
  package = pkg,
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
