# DBItest's getting-started, compliance, driver and connection tests against one probe backend,
# with whichever DBI comes first on the library path. Prints the tests with their counts.
# Run as: R_LIBS=... Rscript load-dbitest.R <package>
suppressPackageStartupMessages(library(DBI))
pkg <- commandArgs(TRUE)[[1]]
drv <- switch(
  pkg,
  probebackend = probebackend::Probe(),
  probeload = probeload::Probe(),
  probes7 = probes7::ProbeS7(),
  probes7load = probes7load::ProbeS7()
)
invisible(DBItest::make_context(drv, list(), name = pkg))
rep <- testthat::ListReporter$new()
rep$start_reporter()
rep$start_file("dbitest")
invisible(capture.output(testthat::with_reporter(rep, {
  DBItest::test_getting_started()
  DBItest::test_compliance()
  DBItest::test_driver()
  DBItest::test_connection()
})))
df <- as.data.frame(rep$get_results())
df$test <- sub("^DBItest\\[[^]]*\\]: ", "", df$test)
cat(
  pkg,
  "installed against DBI from",
  basename(dirname(find.package(pkg))),
  "; DBI from",
  basename(dirname(find.package("DBI"))),
  "\n"
)
cat(
  "  tests:",
  nrow(df),
  "expectations:",
  sum(df$nb),
  "failed:",
  sum(df$failed),
  "errors:",
  sum(df$error),
  "skipped:",
  sum(df$skipped),
  "\n"
)
cat(
  paste0(
    "  ",
    df$test,
    ": ",
    df$nb,
    " expectations, ",
    df$failed,
    " failed",
    ifelse(df$error, ", error", "")
  ),
  sep = "\n"
)
