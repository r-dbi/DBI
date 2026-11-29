# The S7 backend probes7 of the record 2026-11-29-s7-vendored, whose methods for DBI's S7 generics
# are registered with `method<-` at top level and again by S7_on_load() in its .onLoad,
# with whichever probes7, DBI and S7 come first on the library path.
# Run as: R_LIBS=$WORK/lib/probes7-<x>:$WORK/lib/<variant>:$WORK/lib/<S7 library> Rscript probe-s7backend.R
library(S7)
library(DBI)
try_ <- function(label, expr) {
  res <- tryCatch(
    paste(format(expr), collapse = " "),
    error = function(e) paste("error:", strtrim(conditionMessage(e), 90))
  )
  cat("  ", label, ": ", res, "\n", sep = "")
}
lib <- function(p) basename(dirname(find.package(p)))
cat(
  "probes7 from",
  lib("probes7"),
  "; DBI from",
  lib("DBI"),
  "; S7 from",
  lib("S7"),
  "\n"
)
ns <- asNamespace("probes7")
try_(
  "S4 method tables in the namespace of probes7",
  sub("^\\.__T__", "", grep("^\\.__T__", names(ns), value = TRUE))
)
con <- dbConnect(probes7::ProbeS7())
# S7 classes with a package are registered with S4 as "<package>::<name>"
cl <- class(con)[[1]]
try_("class(con)[[1]]", cl)
try_("dbGetQuery()", dbGetQuery(con, "SELECT 1")[[1]])
try_(
  "existsMethod('dbDisconnect', class(con)[[1]])",
  existsMethod("dbDisconnect", cl)
)
try_(
  "selectMethod('dbDisconnect', class(con)[[1]])@defined",
  selectMethod("dbDisconnect", cl)@defined[[1]]
)
try_(
  "existsMethod('dbConnect', class(probes7::ProbeS7())[[1]])",
  existsMethod("dbConnect", class(probes7::ProbeS7())[[1]])
)
if (exists("S4_mirror_method", asNamespace("S7"))) {
  try_(
    "registering one more S4 copy from the sealed namespace of probes7",
    S7:::S4_mirror_method(
      S7:::as_generic(dbDisconnect),
      list(S7::S7_class(con)),
      function(conn, ...) TRUE,
      ns
    )
  )
}
