# Saves a connection of each of probebackend and probeload with saveRDS(),
# or reads them back and probes them, with whichever DBI comes first on the library path.
# Run as: R_LIBS=... Rscript load-rds.R save|read <directory>
args <- commandArgs(TRUE)
dir <- args[[2]]
suppressPackageStartupMessages(library(DBI))
cat("DBI from", basename(dirname(find.package("DBI"))), "\n")
try_ <- function(label, expr) {
  res <- tryCatch(
    paste(format(expr), collapse = " "),
    error = function(e) {
      paste("error:", strtrim(gsub("\n", " ", conditionMessage(e)), 100))
    }
  )
  cat("  ", label, ": ", res, "\n", sep = "")
}
for (name in c("probebackend", "probeload")) {
  file <- file.path(dir, paste0(name, ".rds"))
  if (args[[1]] == "save") {
    drv <- getExportedValue(name, "Probe")()
    saveRDS(dbConnect(drv), file)
    cat("  saved a connection of", name, "\n")
  } else {
    loadNamespace(name)
    con <- readRDS(file)
    cat("##", name, "\n")
    try_("attributes of the connection read back", sort(names(attributes(con))))
    try_("slots of its class now", sort(names(getClass(class(con))@slots)))
    try_("validObject(con)", {
      validObject(con)
      "valid"
    })
    try_("con@.dbi", deparse(con@.dbi))
    try_("dbGetQuery()", dbGetQuery(con, "SELECT 1")[[1]])
  }
}
