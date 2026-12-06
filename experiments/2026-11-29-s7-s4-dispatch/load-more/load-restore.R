# What dbiDefineBackend() keeps of other packages' class unions and subclasses:
# loads the packages in the order given, then reports the cached DBIConnection
# and dispatch on probeunion's union of DBI's classes if it is loaded, with whichever DBI comes first on the library path.
# Run as: R_LIBS=... Rscript load-restore.R <package> ...
suppressPackageStartupMessages(library(DBI))
pkgs <- commandArgs(TRUE)
cat(
  "DBI from",
  basename(dirname(find.package("DBI"))),
  "; loading in this order:",
  pkgs,
  "\n"
)
for (p in pkgs) {
  invisible(loadNamespace(p))
}
try_ <- function(label, expr) {
  res <- tryCatch(
    paste(format(expr), collapse = " "),
    error = function(e) {
      paste("error:", strtrim(gsub("\n", " ", conditionMessage(e)), 100))
    }
  )
  cat("  ", label, ": ", res, "\n", sep = "")
}
cached <- getClass("DBIConnection")
try_("superclasses of the cached DBIConnection", names(cached@contains))
try_("subclasses of the cached DBIConnection", sort(names(cached@subclasses)))
try_(
  ".dbi_abi in the cached DBIConnection, its prototype and DBI's own",
  c(
    ".dbi_abi" %in% names(cached@slots),
    attr(cached@prototype, ".dbi_abi", exact = TRUE),
    attr(
      get(".__C__DBIConnection", asNamespace("DBI"))@prototype,
      ".dbi_abi",
      exact = TRUE
    )
  )
)
u <- if ("probeunion" %in% pkgs) asNamespace("probeunion")
if (!is.null(u)) {
  try_("probe_kind(<ProbeUConnection>)", u$probe_kind(u$new_conn()))
}
for (p in intersect(c("probeload", "probeloadh"), pkgs)) {
  con <- tryCatch(dbConnect(asNamespace(p)$Probe()), error = function(e) {
    cat(
      "  dbConnect() with ",
      p,
      ": ",
      strtrim(gsub("\n", " ", conditionMessage(e)), 110),
      "\n",
      sep = ""
    )
    NULL
  })
  if (is.null(con)) {
    next
  }
  if (!is.null(u)) {
    try_(paste0("probe_kind(<", p, " connection>)"), u$probe_kind(con))
    try_(
      paste0("is(<", p, " connection>, 'ProbeDBIConnOrResult')"),
      is(con, "ProbeDBIConnOrResult")
    )
  }
  try_(paste0(".dbi_abi of the ", p, " connection"), con@.dbi_abi)
}
