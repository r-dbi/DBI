# What installed packages froze at installation: the class definitions (.__C__) and method tables (.__T__)
# in their lazy-load databases, and which of the class definitions extend DBI's classes or copy them.
# Reads the index of each lazy-load database and loads the namespace.
# Run as: R_LIBS=... Rscript frozen.R <package>...
dbi <- c(
  "DBIObject",
  "DBIDriver",
  "DBIConnection",
  "DBIResult",
  "DBIResultArrow"
)
for (pkg in commandArgs(TRUE)) {
  path <- find.package(pkg)
  vars <- names(readRDS(file.path(path, "R", paste0(pkg, ".rdx")))$variables)
  cls <- vars[startsWith(vars, ".__C__")]
  ns <- asNamespace(pkg)
  hits <- character()
  for (v in cls) {
    def <- get0(v, envir = ns, inherits = FALSE)
    name <- substring(v, 7)
    if (
      methods::is(def, "classRepresentation") &&
        ((name %in% dbi && identical(def@package, "DBI")) ||
          any(names(def@contains) %in% dbi))
    ) {
      hits <- c(hits, name)
    }
  }
  cat(
    pkg,
    format(packageVersion(pkg)),
    "from",
    basename(dirname(path)),
    ": .__C__",
    length(cls),
    ", .__T__",
    sum(startsWith(vars, ".__T__")),
    ", extending or copying DBI's classes:",
    if (length(hits)) paste(hits, collapse = " ") else "none",
    "\n"
  )
}
