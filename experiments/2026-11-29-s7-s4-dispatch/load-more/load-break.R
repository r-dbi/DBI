# Loads backends in the order given, reporting after each what the methods package's class cache
# holds for DBIConnection, then connects with each and queries,
# with whichever DBI comes first on the library path.
# Run as: R_LIBS=... Rscript load-break.R <package> ...
suppressPackageStartupMessages(library(DBI))
pkgs <- commandArgs(TRUE)
cat(
  "DBI from",
  basename(dirname(find.package("DBI"))),
  "; loading in this order:",
  pkgs,
  "\n"
)
table <- get(".classTable", envir = asNamespace("methods"))
own <- get(".__C__DBIConnection", asNamespace("DBI"))
state <- function() {
  x <- table[["DBIConnection"]]
  defs <- if (is.list(x)) x else list(x)
  paste(
    vapply(
      defs,
      function(d) {
        paste0(
          "from ",
          d@package,
          if (identical(d, own)) {
            " (DBI's own)"
          } else if (identical(d@slots, own@slots)) {
            " (DBI's slots, with subclasses or unions added)"
          } else {
            " (a stale copy, other slots)"
          },
          ", .dbi_abi ",
          if (".dbi_abi" %in% names(d@slots)) "present" else "absent"
        )
      },
      ""
    ),
    collapse = "; "
  )
}
cat("  cached DBIConnection before:", state(), "\n")
for (p in pkgs) {
  invisible(loadNamespace(p))
  cat("  cached DBIConnection after loading ", p, ": ", state(), "\n", sep = "")
}
if (identical(Sys.getenv("RESTORE"), "true")) {
  DBI:::restore_dbi_classes()
  cat(
    "  cached DBIConnection after DBI:::restore_dbi_classes():",
    state(),
    "\n"
  )
}
for (p in pkgs) {
  ctor <- get0("Probe", asNamespace(p)) %||% get0("ProbeS7", asNamespace(p))
  res <- tryCatch(
    {
      con <- dbConnect(ctor())
      abi <- tryCatch(con@.dbi_abi, error = function(e) "none")
      paste0(
        "dbGetQuery() gives ",
        dbGetQuery(con, "SELECT 1")[[1]],
        ", .dbi_abi ",
        abi
      )
    },
    error = function(e) {
      paste(class(e)[[1]], strtrim(gsub("\n", " ", conditionMessage(e)), 120))
    }
  )
  cat("  ", p, ": ", res, "\n", sep = "")
}
