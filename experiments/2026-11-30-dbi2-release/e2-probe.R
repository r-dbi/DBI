# Loads one package with whichever copies come first on the library path and reports on one line:
# whether it loads, what its installation froze of DBI's classes,
# how many of its classes that extend DBIObject have DBI's current slots,
# and what DBI 2.x's backend check says.
# Run as: R_LIBS=... Rscript e2-probe.R <package>
pkg <- commandArgs(TRUE)[[1]]
out <- function(...) cat(pkg, ..., sep = "\t")
loaded <- tryCatch(
  {
    suppressPackageStartupMessages(loadNamespace(pkg))
    TRUE
  },
  error = function(e) {
    out("load error", gsub("\\s+", " ", conditionMessage(e)), "\n")
    FALSE
  }
)
if (loaded) {
  dbi <- c(
    "DBIObject",
    "DBIDriver",
    "DBIConnection",
    "DBIResult",
    "DBIResultArrow"
  )
  ns <- asNamespace(pkg)
  rdx <- file.path(find.package(pkg), "R", paste0(pkg, ".rdx"))
  vars <- names(readRDS(rdx)$variables)
  frozen <- vars[startsWith(vars, ".__C__")]
  frozen_dbi <- 0L
  for (v in frozen) {
    def <- get0(v, envir = ns, inherits = FALSE)
    if (
      methods::is(def, "classRepresentation") &&
        ((substring(v, 7) %in% dbi && identical(def@package, "DBI")) ||
          any(names(def@contains) %in% dbi))
    ) {
      frozen_dbi <- frozen_dbi + 1L
    }
  }
  # The package's classes as the session's class cache has them
  classes <- methods::getClasses(ns)
  ext <- 0L
  current <- 0L
  # From DBI's namespace: a frozen copy in the class cache may lack DBI's slots
  dbi_slots <- names(asNamespace("DBI")$.__C__DBIObject@slots)
  for (cl in classes) {
    def <- methods::getClassDef(cl, package = pkg)
    if (is.null(def) || !methods::extends(def, "DBIObject")) {
      next
    }
    ext <- ext + 1L
    if (all(dbi_slots %in% names(def@slots))) {
      current <- current + 1L
    }
  }
  check <- if (exists("check_backends", asNamespace("DBI"))) {
    tryCatch(
      {
        DBI:::check_backends()
        "passes"
      },
      DBI_frozen_backend = function(e) {
        paste0(
          "refuses: ",
          sub("'.*", "", sub("^Package '", "", conditionMessage(e)))
        )
      },
      error = function(e) paste("error:", conditionMessage(e))
    )
  } else {
    "no check"
  }
  out(
    "loads",
    paste0("frozen .__C__ ", length(frozen), ", extending DBI's ", frozen_dbi),
    paste0("classes extending DBIObject ", ext, ", with DBI's slots ", current),
    check,
    "\n"
  )
}
