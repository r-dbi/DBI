# Whether the backend check notices namespaces that were unloaded and loaded between two connections,
# with whichever DBI comes first on the library path and probebackend converted.
# Case 1: one namespace unloaded and a stale RSQLite loaded, so that the number of loaded namespaces stays the same.
# Case 2: a converted RSQLite unloaded and a stale one loaded under the same name.
# Run as: R_LIBS=... Rscript e3-reload.R <library with RSQLite converted> <library with RSQLite as is>
args <- commandArgs(TRUE)
suppressPackageStartupMessages(library(DBI))
cat("DBI", format(packageVersion("DBI")), "\n")
try_connect <- function(label) {
  res <- tryCatch(
    {
      dbConnect(probebackend::Probe())
      "connects"
    },
    error = function(e) {
      paste(
        "refused:",
        sub("'.*", "", sub("^Package '", "", conditionMessage(e)))
      )
    }
  )
  cat(
    label,
    ": ",
    length(loadedNamespaces()),
    " namespaces loaded; dbConnect(): ",
    res,
    "\n",
    sep = ""
  )
}
# RSQLite's imports, so that loading RSQLite adds one namespace only
for (p in c("bit64", "blob", "memoise", "rlang", "withr")) {
  invisible(loadNamespace(p))
}
try_connect("Case 1, before")
unloadNamespace("withr")
invisible(loadNamespace("RSQLite", lib.loc = args[[2]]))
try_connect("Case 1, withr unloaded, RSQLite as is loaded")
unloadNamespace("RSQLite")
invisible(loadNamespace("RSQLite", lib.loc = args[[1]]))
try_connect("Case 2, RSQLite converted loaded instead")
unloadNamespace("RSQLite")
invisible(loadNamespace("RSQLite", lib.loc = args[[2]]))
try_connect("Case 2, RSQLite as is loaded again under the same name")
