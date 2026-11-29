# Builds and installs DBI variants that refuse backends installed against an older DBI,
# from the source of the variant main that build-dbi.R of the record 2026-11-29-s7-vendored wrote.
# Usage: Rscript stale-build-dbi.R <variant>
# The source is $WORK/src/<variant>, the library $WORK/lib/<variant>.
# Variants, both with a slot .dbi_abi in DBIObject and the code in stale-check.R:
#   stamp   dbConnect() checks the class of `drv` before dispatching;
#   stampi  an initialize() method for DBIObject checks the class of every new object.
args <- commandArgs(TRUE)
variant <- args[[1]]
here <- dirname(normalizePath(sub(
  "^--file=",
  "",
  grep("^--file=", commandArgs(FALSE), value = TRUE)
)))
work <- Sys.getenv(
  "WORK",
  file.path(
    if (nzchar(Sys.getenv("TMPDIR"))) Sys.getenv("TMPDIR") else "/tmp",
    "s7-s4-dispatch"
  )
)
dir <- file.path(work, "src", variant)
unlink(dir, recursive = TRUE)
dir.create(dir, recursive = TRUE)
file.copy(
  list.files(
    file.path(work, "src", "main"),
    full.names = TRUE,
    all.files = TRUE,
    no.. = TRUE
  ),
  dir,
  recursive = TRUE
)
replace_block <- function(file, old, new) {
  path <- file.path(dir, file)
  text <- paste(readLines(path), collapse = "\n")
  stopifnot(grepl(old, text, fixed = TRUE))
  writeLines(sub(old, new, text, fixed = TRUE), path)
}

replace_block(
  "R/01-DBIObject.R",
  'setClass("DBIObject", "VIRTUAL")',
  'setClass(\n  "DBIObject",\n  representation("VIRTUAL", .dbi_abi = "integer"),\n  prototype = prototype(.dbi_abi = 2L)\n)'
)
file.copy(
  file.path(here, "stale-check.R"),
  file.path(dir, "R", "stale-check.R")
)
if (variant == "stamp") {
  replace_block(
    "R/dbConnect.R",
    '  def = function(drv, ...) {\n    otel_local_active_span("dbConnect", drv)',
    '  def = function(drv, ...) {\n    check_backend(drv)\n    otel_local_active_span("dbConnect", drv)'
  )
}
if (variant == "stampi") {
  cat(
    "",
    "setMethod(\"initialize\", \"DBIObject\", function(.Object, ...) {",
    "  check_backend(.Object)",
    "  methods::callNextMethod()",
    "})",
    file = file.path(dir, "R", "stale-check.R"),
    sep = "\n",
    append = TRUE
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
