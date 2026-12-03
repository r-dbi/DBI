# Cost of the check of stale-check.R, with probebackend installed against whichever DBI comes first.
# Run as: R_LIBS=$WORK/lib/probe-<variant>:$WORK/lib/<variant> Rscript stale-bench.R
library(DBI)
cat("DBI from", basename(dirname(find.package("DBI"))), "\n")
drv <- probebackend::Probe()
# Variant main has no check: time an empty function instead
check <- get0("check_backend", asNamespace("DBI"), ifnotfound = function(obj) {
  NULL
})
print(
  bench::mark(
    `probebackend::Probe(), new() of the driver` = probebackend::Probe(),
    `dbConnect(drv)` = dbConnect(drv),
    `the check alone, for a class that passed` = check(drv),
    min_iterations = 20000,
    check = FALSE
  )[, c("expression", "min", "median")]
)
