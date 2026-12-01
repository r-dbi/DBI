# Builds and installs a DBI 2.x candidate into a library of its own.
# Usage: [R_LIBS=$WORK/lib/S7m] Rscript build-dbi2.R <variant>
# The source is $WORK/src/<variant>, the library $WORK/lib/<variant>.
# S4 variants, from the source of `main` that build-dbi.R of the record 2026-11-29-s7-vendored wrote:
#   v2          version 2.0.0, with backend-check.R and dbiDefineBackend() from
#               load-more/define-backend.R of the record 2026-11-29-s7-s4-dispatch,
#               and a check that refuses packages whose installation froze classes extending DBI's classes,
#               in dbConnect() once `drv` is forced, and in dbDriver() once the driver exists;
#   v21add      v2 as 2.1.0, DBIObject gains a slot .dbi_ver, integer, prototype 1L;
#   v21super    v2 as 2.1.0, a new virtual class DBIClosable between DBIObject and DBIConnection,
#               with a new generic dbIsClosable() and a method for it;
#   v22default  v21add as 2.2.0, the prototype of .dbi_ver changes to 2L;
#   v22rename   v21add as 2.2.0, .dbi_ver is renamed to .dbi_rev;
#   v22remove   v21add as 2.2.0, .dbi_ver is removed again.
# S7 variants, the same from the source of `s7m` that build-dbi.R of the record 2026-11-29-s7-s4-dispatch wrote,
# installed with S7m first on the library path:
#   v2s7, v21s7add, v21s7super, v22s7default, v22s7rename, v22s7remove.
args <- commandArgs(TRUE)
variant <- args[[1]]
here <- dirname(normalizePath(sub(
  "^--file=",
  "",
  grep("^--file=", commandArgs(FALSE), value = TRUE)
)))
work <- Sys.getenv("WORK")
stopifnot(nzchar(work))

s7 <- grepl("s7", variant)
base <- switch(
  sub("s7", "", variant),
  v2 = if (s7) "s7m" else "main",
  v21add = ,
  v21super = if (s7) "v2s7" else "v2",
  v22default = ,
  v22rename = ,
  v22remove = if (s7) "v21s7add" else "v21add",
  stop("Unknown variant ", variant)
)
dir <- file.path(work, "src", variant)
unlink(dir, recursive = TRUE)
dir.create(dir, recursive = TRUE)
file.copy(
  list.files(
    file.path(work, "src", base),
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
set_version <- function(version) {
  path <- file.path(dir, "DESCRIPTION")
  lines <- readLines(path)
  lines <- sub("^Version: .*", paste0("Version: ", version), lines)
  writeLines(lines, path)
}

if (base %in% c("main", "s7m")) {
  set_version("2.0.0")
  file.copy(
    file.path(here, "backend-check.R"),
    file.path(dir, "R", "backend-check.R")
  )
  file.copy(
    file.path(
      here,
      "..",
      "2026-11-29-s7-s4-dispatch",
      "load-more",
      "define-backend.R"
    ),
    file.path(dir, "R", "define-backend.R")
  )
  cat(
    "export(dbiDefineBackend)\n",
    file = file.path(dir, "NAMESPACE"),
    append = TRUE
  )
  if (s7) {
    replace_block(
      "R/dbConnect.R",
      '  otel_local_active_span("dbConnect", drv)\n  S7_dispatch()',
      '  force(drv)\n  check_backends()\n  otel_local_active_span("dbConnect", drv)\n  S7_dispatch()'
    )
  } else {
    replace_block(
      "R/dbConnect.R",
      '  def = function(drv, ...) {\n    otel_local_active_span("dbConnect", drv)',
      '  def = function(drv, ...) {\n    force(drv)\n    check_backends()\n    otel_local_active_span("dbConnect", drv)'
    )
  }
  replace_block(
    "R/dbDriver.R",
    'def = function(drvName, ...) standardGeneric("dbDriver")',
    'def = function(drvName, ...) {\n    drv <- standardGeneric("dbDriver")\n    check_backends()\n    drv\n  }'
  )
} else if (grepl("^v21", variant)) {
  set_version("2.1.0")
} else {
  set_version("2.2.0")
}

if (variant == "v21add") {
  replace_block(
    "R/01-DBIObject.R",
    'setClass("DBIObject", "VIRTUAL")',
    'setClass(\n  "DBIObject",\n  representation("VIRTUAL", .dbi_ver = "integer"),\n  prototype = prototype(.dbi_ver = 1L)\n)'
  )
}
if (variant == "v22default") {
  replace_block(
    "R/01-DBIObject.R",
    "prototype = prototype(.dbi_ver = 1L)",
    "prototype = prototype(.dbi_ver = 2L)"
  )
}
if (variant == "v22rename") {
  replace_block(
    "R/01-DBIObject.R",
    'representation("VIRTUAL", .dbi_ver = "integer"),\n  prototype = prototype(.dbi_ver = 1L)',
    'representation("VIRTUAL", .dbi_rev = "integer"),\n  prototype = prototype(.dbi_rev = 1L)'
  )
}
if (variant == "v22remove") {
  replace_block(
    "R/01-DBIObject.R",
    'setClass(\n  "DBIObject",\n  representation("VIRTUAL", .dbi_ver = "integer"),\n  prototype = prototype(.dbi_ver = 1L)\n)',
    'setClass("DBIObject", "VIRTUAL")'
  )
}
if (variant == "v21super") {
  replace_block(
    "R/03-DBIConnection.R",
    'setClass("DBIConnection", contains = c("DBIObject", "VIRTUAL"))',
    paste0(
      'setClass("DBIClosable", contains = c("DBIObject", "VIRTUAL"))\n',
      'setClass("DBIConnection", contains = c("DBIClosable", "VIRTUAL"))\n',
      'setGeneric("dbIsClosable", function(x) standardGeneric("dbIsClosable"))\n',
      'setMethod("dbIsClosable", "DBIClosable", function(x) TRUE)'
    )
  )
  cat(
    "exportClasses(DBIClosable)\nexportMethods(dbIsClosable)\n",
    file = file.path(dir, "NAMESPACE"),
    append = TRUE
  )
}

# S7 variants
s7_object <- 'DBIObject <- new_class("DBIObject", package = NULL, abstract = TRUE)'
s7_object_ver <- function(name, default) {
  paste0(
    'DBIObject <- new_class(\n  "DBIObject",\n  package = NULL,\n  abstract = TRUE,\n',
    "  properties = list(",
    name,
    " = new_property(class_integer, default = ",
    default,
    "))\n)"
  )
}
if (variant == "v21s7add") {
  replace_block("R/01-DBIObject.R", s7_object, s7_object_ver(".dbi_ver", "1L"))
}
if (variant == "v22s7default") {
  replace_block(
    "R/01-DBIObject.R",
    s7_object_ver(".dbi_ver", "1L"),
    s7_object_ver(".dbi_ver", "2L")
  )
}
if (variant == "v22s7rename") {
  replace_block(
    "R/01-DBIObject.R",
    s7_object_ver(".dbi_ver", "1L"),
    s7_object_ver(".dbi_rev", "1L")
  )
}
if (variant == "v22s7remove") {
  replace_block("R/01-DBIObject.R", s7_object_ver(".dbi_ver", "1L"), s7_object)
}
if (variant == "v21s7super") {
  replace_block(
    "R/03-DBIConnection.R",
    'DBIConnection <- new_class("DBIConnection", parent = DBIObject,',
    paste0(
      'DBIClosable <- new_class("DBIClosable", parent = DBIObject, package = NULL, abstract = TRUE)\n',
      "S4_register(DBIClosable)\n",
      'dbIsClosable <- new_generic("dbIsClosable", "x")\n',
      "method(dbIsClosable, DBIClosable) <- function(x) TRUE\n",
      'DBIConnection <- new_class("DBIConnection", parent = DBIClosable,'
    )
  )
  cat(
    "export(DBIClosable, dbIsClosable)\n",
    file = file.path(dir, "NAMESPACE"),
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
