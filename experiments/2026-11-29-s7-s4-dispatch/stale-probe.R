# Connects with the RSQLite and duckdb binaries, built against DBI 1.3.0,
# with probebackend and probes7 if they come first on the library path, installed from source against some DBI variant,
# and with an S4 class that is no DBI class,
# and reports how a DBI variant from stale-build-dbi.R reacts.
# Run as: [R_DBI_STALE_BACKEND=warn|none] R_LIBS=$WORK/lib/probe-<variant>:$WORK/lib/<variant>:... Rscript stale-probe.R
library(DBI)
cat(
  "DBI",
  format(packageVersion("DBI")),
  "from",
  basename(dirname(find.package("DBI"))),
  "; R_DBI_STALE_BACKEND =",
  Sys.getenv("R_DBI_STALE_BACKEND", "(unset)"),
  "\n"
)
report <- function(label, expr) {
  res <- withCallingHandlers(
    tryCatch(
      {
        x <- expr
        paste("ok:", class(x)[[1]])
      },
      error = function(e) {
        paste0(
          "error of class ",
          class(e)[[1]],
          ", call ",
          deparse(conditionCall(e))[[1]],
          ":\n    ",
          gsub("\n", "\n    ", conditionMessage(e))
        )
      }
    ),
    warning = function(w) {
      cat(
        "  ",
        label,
        ": warning of class ",
        class(w)[[1]],
        ":\n    ",
        gsub("\n", "\n    ", conditionMessage(w)),
        "\n",
        sep = ""
      )
      invokeRestart("muffleWarning")
    }
  )
  cat("  ", label, ": ", res, "\n", sep = "")
}
# A driver class that does not extend DBI's classes
setClass("NotADriver", representation(x = "numeric"))
drivers <- list(
  RSQLite = function() RSQLite::SQLite(),
  duckdb = function() duckdb::duckdb(),
  probebackend = function() probebackend::Probe(),
  probes7 = function() probes7::ProbeS7(),
  `an S4 class that does not extend DBIObject` = function() {
    new("NotADriver", x = 1)
  }
)
lib <- function(p) basename(dirname(find.package(p)))
for (p in c("probebackend", "probes7")) {
  if (requireNamespace(p, quietly = TRUE)) {
    cat(p, "installed against DBI from", lib(p), "\n")
  } else {
    drivers[[p]] <- NULL
  }
}
for (name in names(drivers)) {
  cat("\n##", name, "\n")
  drv <- NULL
  report("create the driver", drv <- drivers[[name]]())
  if (!is.null(drv)) {
    con <- NULL
    report("dbConnect()", con <- dbConnect(drv))
    if (!is.null(con)) {
      report("dbGetQuery()", dbGetQuery(con, "SELECT 1 AS a"))
      report(
        "a second dbConnect() in the same session",
        dbDisconnect(dbConnect(drv))
      )
      cat(
        "  slot .dbi_abi of the connection:",
        tryCatch(con@.dbi_abi, error = function(e) "none"),
        "\n"
      )
      dbDisconnect(con)
    }
  }
}
