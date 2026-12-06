# A backend that defines its classes at top level, loaded with pkgload::load_all() from its source,
# as devtools::test() does, with whichever DBI comes first on the library path.
# Run as: R_LIBS=... Rscript e3-loadall.R <source of probebackend>
suppressPackageStartupMessages(library(DBI))
cat("DBI", format(packageVersion("DBI")), "\n")
suppressMessages(pkgload::load_all(commandArgs(TRUE)[[1]], quiet = TRUE))
res <- tryCatch(
  {
    con <- dbConnect(probebackend::Probe())
    paste("connects; slots", paste(methods::slotNames(con), collapse = " "))
  },
  error = function(e) paste("refused:", sub("\n.*", "", conditionMessage(e)))
)
cat("dbConnect(probebackend::Probe()):", res, "\n")
