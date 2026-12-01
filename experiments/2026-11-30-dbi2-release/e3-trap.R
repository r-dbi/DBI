# The load-order trap of the record 2026-11-29-s7-s4-dispatch, with the DBI that comes first on the library path:
# loads the packages given in order, then shows whether the class cache holds DBI's own DBIConnection,
# the slots of the load-time backends' classes, and what dbConnect() and DBI's backend check say.
# Run as: R_LIBS=... Rscript e3-trap.R <package>...
suppressPackageStartupMessages(library(DBI))
cat("DBI", format(packageVersion("DBI")), "\n")
own <- function() {
  cached <- get(".classTable", envir = asNamespace("methods"))[[
    "DBIConnection"
  ]]
  if (is.list(cached)) {
    cached <- cached[["DBI"]]
  }
  identical(
    names(cached@slots),
    names(asNamespace("DBI")$.__C__DBIConnection@slots)
  )
}
for (pkg in commandArgs(TRUE)) {
  loadNamespace(pkg)
  cat(
    "after loading ",
    pkg,
    ": cached DBIConnection has DBI's slots: ",
    own(),
    "; slots of DBIConnection in the cache: ",
    paste(names(getClass("DBIConnection")@slots), collapse = " "),
    "\n",
    sep = ""
  )
}
show <- function(cl) {
  def <- getClassDef(cl)
  if (!is.null(def)) {
    cat(cl, "from", def@package, "has slots:", names(def@slots), "\n")
  }
}
for (cl in c("SQLiteConnection", "ExtConnection", "ProbeConnection")) {
  show(cl)
}
try_connect <- function(label, expr) {
  res <- tryCatch(
    withCallingHandlers(
      {
        con <- expr
        paste(
          "connects; class",
          class(con),
          "; slots",
          paste(methods::slotNames(con), collapse = " ")
        )
      },
      warning = function(w) {
        cat(
          label,
          ": warning: ",
          sub("\n.*", "", conditionMessage(w)),
          "\n",
          sep = ""
        )
        invokeRestart("muffleWarning")
      }
    ),
    error = function(e) {
      if (inherits(e, "DBI_frozen_backend")) {
        paste("refused:", sub("\n.*", "", conditionMessage(e)))
      } else {
        paste("error:", conditionMessage(e))
      }
    }
  )
  cat(label, ": ", res, "\n", sep = "")
}
if (requireNamespace("RSQLite", quietly = TRUE)) {
  try_connect(
    "dbConnect(RSQLite::SQLite())",
    dbConnect(RSQLite::SQLite(), ":memory:")
  )
}
if ("probebackend" %in% loadedNamespaces()) {
  try_connect(
    "dbConnect(probebackend::Probe())",
    dbConnect(probebackend::Probe())
  )
}
if ("extsqlite" %in% loadedNamespaces()) {
  try_connect("extsqlite::ext_connect()", extsqlite::ext_connect())
}
