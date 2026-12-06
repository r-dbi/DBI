# Dispatch on the connections of the four probe backends, in one session
# with whichever DBI comes first on the library path.
# Run as: R_LIBS=<backend libraries>:$WORK/lib/<variant>:$WORK/lib/S7m:... Rscript load-bench.R
suppressPackageStartupMessages(library(DBI))
cat("DBI from", basename(dirname(find.package("DBI"))), "\n")
cons <- list(
  probebackend = dbConnect(probebackend::Probe()),
  probeload = dbConnect(probeload::Probe()),
  probes7 = dbConnect(probes7::ProbeS7()),
  probes7load = dbConnect(probes7load::ProbeS7())
)
exprs <- list()
for (name in names(cons)) {
  exprs[[paste0("dbIsValid(), ", name)]] <- bquote(dbIsValid(cons[[.(name)]]))
  exprs[[paste0("dbGetQuery(), ", name)]] <- bquote(dbGetQuery(
    cons[[.(name)]],
    "SELECT 1"
  ))
}
print(
  bench::mark(exprs = exprs, min_iterations = 20000, check = FALSE)[, c(
    "expression",
    "min",
    "median"
  )],
  n = Inf
)
