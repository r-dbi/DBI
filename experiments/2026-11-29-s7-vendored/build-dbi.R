# Builds and installs a variant of DBI into a library of its own.
# Usage: R_LIBS=$WORK/lib/S7 Rscript build-dbi.R <path to DBI checkout> <variant>
# The library is $WORK/lib/<variant>.
# Variants:
#   main  the checkout as is (S4 classes, S4 generics)
#   s7v   for the vendored S7 in S7/, which must come first on the library path:
#         - DBIObject, DBIDriver, DBIConnection, DBIResult and DBIResultArrow
#           as abstract S7 classes with `package = NULL`, registered with S4,
#           DBIConnection with an S7 property `.dbi`, the S7 class objects exported;
#         - dbConnect(), dbDisconnect() and dbGetQuery() as S7 generics
#           made available as S4 generics with S4_generic(),
#           DBI's own methods for them registered with `method<-`;
#         - every other generic and method stays S4.
args <- commandArgs(TRUE)
src <- normalizePath(args[[1]])
variant <- args[[2]]
work <- Sys.getenv(
  "WORK",
  file.path(
    if (nzchar(Sys.getenv("TMPDIR"))) Sys.getenv("TMPDIR") else "/tmp",
    "s7-795-vendored"
  )
)

dir <- file.path(work, "src", variant)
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

if (variant == "s7v") {
  cat(
    "Imports:\n    S7 (>= 1.0.0.9000)\n",
    file = file.path(dir, "DESCRIPTION"),
    append = TRUE
  )
  cat(
    "import(S7)",
    "export(DBIObject, DBIDriver, DBIConnection, DBIResult, DBIResultArrow)",
    file = file.path(dir, "NAMESPACE"),
    sep = "\n",
    append = TRUE
  )

  # Classes, as the variant `s7` of the record 2026-11-29-s7
  replace_line(
    "R/01-DBIObject.R",
    'setClass("DBIObject", "VIRTUAL")',
    c(
      'DBIObject <- new_class("DBIObject", package = NULL, abstract = TRUE)',
      "S4_register(DBIObject)"
    )
  )
  for (cl in c("DBIDriver", "DBIResult", "DBIResultArrow")) {
    file <- c(
      DBIDriver = "R/02-DBIDriver.R",
      DBIResult = "R/04-DBIResult.R",
      DBIResultArrow = "R/07-DBIResultArrow.R"
    )[[cl]]
    replace_line(
      file,
      sprintf('setClass("%s", contains = c("DBIObject", "VIRTUAL"))', cl),
      c(
        sprintf(
          '%s <- new_class("%s", parent = DBIObject, package = NULL, abstract = TRUE)',
          cl,
          cl
        ),
        sprintf("S4_register(%s)", cl)
      )
    )
  }
  replace_line(
    "R/03-DBIConnection.R",
    'setClass("DBIConnection", contains = c("DBIObject", "VIRTUAL"))',
    c(
      'DBIConnection <- new_class("DBIConnection", parent = DBIObject, package = NULL, abstract = TRUE,',
      "  properties = list(.dbi = class_list)",
      ")",
      "S4_register(DBIConnection)"
    )
  )

  # Generics: S7 generics, exported as S4 generics
  replace_block(
    "R/dbConnect.R",
    'setGeneric(\n  "dbConnect",\n  def = function(drv, ...) {\n    otel_local_active_span("dbConnect", drv)\n    standardGeneric("dbConnect")\n  },\n  valueClass = "DBIConnection"\n)',
    'S4_generic(new_generic("dbConnect", "drv", function(drv, ...) {\n  otel_local_active_span("dbConnect", drv)\n  S7_dispatch()\n}))'
  )
  replace_line(
    "R/dbDisconnect.R",
    'setGeneric("dbDisconnect", def = function(conn, ...) {',
    'S4_generic(new_generic("dbDisconnect", "conn", function(conn, ...) {'
  )
  replace_line(
    "R/dbDisconnect.R",
    '  standardGeneric("dbDisconnect")',
    "  S7_dispatch()"
  )
  replace_line("R/dbDisconnect.R", "})", "}))")
  replace_line(
    "R/dbGetQuery.R",
    'setGeneric("dbGetQuery", def = function(conn, statement, ...) {',
    'S4_generic(new_generic("dbGetQuery", c("conn", "statement"), function(conn, statement, ...) {'
  )
  replace_line(
    "R/dbGetQuery.R",
    '  standardGeneric("dbGetQuery")',
    "  S7_dispatch()"
  )
  replace_line("R/dbGetQuery.R", "})", "}))")

  # DBI's own methods for these generics, registered with `method<-`
  replace_line(
    "R/dbConnect_DBIConnector.R",
    'setMethod("dbConnect", signature("DBIConnector"), dbConnect_DBIConnector)',
    'method(dbConnect, methods::getClass("DBIConnector")) <- dbConnect_DBIConnector'
  )
  replace_block(
    "R/dbGetQuery_DBIConnection_character.R",
    'setMethod(\n  "dbGetQuery",\n  signature("DBIConnection", "character"),\n  dbGetQuery_DBIConnection_character\n)',
    "method(dbGetQuery, list(DBIConnection, class_character)) <-\n  dbGetQuery_DBIConnection_character"
  )
}

lib <- file.path(work, "lib", variant)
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
