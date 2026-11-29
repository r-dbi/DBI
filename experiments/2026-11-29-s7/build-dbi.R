# Builds and installs variants of DBI into separate libraries under $WORK.
# Usage: Rscript build-dbi.R <path to DBI checkout> <variant> [<name>]
# The library is $WORK/lib/<name>, <name> defaults to <variant>.
# Variants:
#   main      the checkout as is (S4 classes, S4 generics)
#   s7        S7 base classes registered with S4 under their old names,
#             DBIConnection with an S7 property `.dbi`, S4 generics kept
#   s7-nodbi  as `s7`, without the `.dbi` property
#   s7gen     S4 classes kept, `dbConnect()` and `dbDisconnect()` as S7 generics
args <- commandArgs(TRUE)
src <- normalizePath(args[[1]])
variant <- args[[2]]
name <- if (length(args) >= 3) args[[3]] else variant
work <- Sys.getenv(
  "WORK",
  file.path(
    if (nzchar(Sys.getenv("TMPDIR"))) Sys.getenv("TMPDIR") else "/tmp",
    "s7-795"
  )
)

dir <- file.path(work, "src", name)
unlink(dir, recursive = TRUE)
dir.create(dirname(dir), recursive = TRUE, showWarnings = FALSE)
# Copy tracked files only
files <- system2("git", c("-C", src, "ls-files"), stdout = TRUE)
files <- files[!startsWith(files, "experiments/")]
for (f in files) {
  dir.create(dirname(file.path(dir, f)), recursive = TRUE, showWarnings = FALSE)
  file.copy(file.path(src, f), file.path(dir, f))
}

replace_line <- function(file, old, new) {
  path <- file.path(dir, file)
  lines <- readLines(path)
  i <- which(lines == old)
  stopifnot(length(i) == 1)
  lines <- append(lines[-i], new, after = i - 1)
  writeLines(lines, path)
}

replace_block <- function(file, old, new) {
  path <- file.path(dir, file)
  text <- paste(readLines(path), collapse = "\n")
  stopifnot(grepl(old, text, fixed = TRUE))
  writeLines(sub(old, new, text, fixed = TRUE), path)
}

add_s7_import <- function() {
  cat(
    "Imports:\n    S7 (>= 1.0.0)\n",
    file = file.path(dir, "DESCRIPTION"),
    append = TRUE
  )
  cat("import(S7)\n", file = file.path(dir, "NAMESPACE"), append = TRUE)
}

if (variant %in% c("s7", "s7-nodbi")) {
  add_s7_import()
  dbi_prop <- if (variant == "s7") {
    "properties = list(.dbi = class_list),"
  } else {
    ""
  }
  replace_line(
    "R/01-DBIObject.R",
    'setClass("DBIObject", "VIRTUAL")',
    c(
      'DBIObject <- new_class("DBIObject", package = NULL, abstract = TRUE)',
      "S4_register(DBIObject)"
    )
  )
  replace_line(
    "R/02-DBIDriver.R",
    'setClass("DBIDriver", contains = c("DBIObject", "VIRTUAL"))',
    c(
      'DBIDriver <- new_class("DBIDriver", parent = DBIObject, package = NULL, abstract = TRUE)',
      "S4_register(DBIDriver)"
    )
  )
  replace_line(
    "R/03-DBIConnection.R",
    'setClass("DBIConnection", contains = c("DBIObject", "VIRTUAL"))',
    c(
      'DBIConnection <- new_class("DBIConnection", parent = DBIObject, package = NULL, abstract = TRUE,',
      dbi_prop,
      ")",
      "S4_register(DBIConnection)"
    )
  )
  replace_line(
    "R/04-DBIResult.R",
    'setClass("DBIResult", contains = c("DBIObject", "VIRTUAL"))',
    c(
      'DBIResult <- new_class("DBIResult", parent = DBIObject, package = NULL, abstract = TRUE)',
      "S4_register(DBIResult)"
    )
  )
  replace_line(
    "R/07-DBIResultArrow.R",
    'setClass("DBIResultArrow", contains = c("DBIObject", "VIRTUAL"))',
    c(
      'DBIResultArrow <- new_class("DBIResultArrow", parent = DBIObject, package = NULL, abstract = TRUE)',
      "S4_register(DBIResultArrow)"
    )
  )
}

if (variant == "s7gen") {
  add_s7_import()
  replace_block(
    "R/dbConnect.R",
    'setGeneric(\n  "dbConnect",\n  def = function(drv, ...) {\n    otel_local_active_span("dbConnect", drv)\n    standardGeneric("dbConnect")\n  },\n  valueClass = "DBIConnection"\n)',
    'dbConnect <- new_generic("dbConnect", "drv", function(drv, ...) {\n  otel_local_active_span("dbConnect", drv)\n  S7_dispatch()\n})'
  )
  replace_line(
    "R/dbConnect_DBIConnector.R",
    'setMethod("dbConnect", signature("DBIConnector"), dbConnect_DBIConnector)',
    'method(dbConnect, methods::getClass("DBIConnector")) <- dbConnect_DBIConnector'
  )
  replace_line(
    "R/dbDisconnect.R",
    'setGeneric("dbDisconnect", def = function(conn, ...) {',
    'dbDisconnect <- new_generic("dbDisconnect", "conn", function(conn, ...) {'
  )
  replace_line(
    "R/dbDisconnect.R",
    '  standardGeneric("dbDisconnect")',
    "  S7_dispatch()"
  )
  replace_line("NAMESPACE", "exportMethods(dbConnect)", character())
}

lib <- file.path(work, "lib", name)
unlink(lib, recursive = TRUE)
dir.create(lib, recursive = TRUE)
status <- system2(
  file.path(R.home("bin"), "R"),
  c(
    "CMD",
    "INSTALL",
    "--no-docs",
    "--no-multiarch",
    paste0("--library=", lib),
    dir
  )
)
stopifnot(status == 0)
