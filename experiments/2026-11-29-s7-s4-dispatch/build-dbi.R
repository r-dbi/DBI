# Builds and installs a variant of DBI into a library of its own,
# from the source of the variant s7v that build-dbi.R of the record 2026-11-29-s7-vendored wrote.
# Usage: R_LIBS=$WORK/lib/<S7 library> Rscript build-dbi.R <variant>
# The source is $WORK/src/<variant>, the library $WORK/lib/<variant>.
# Variants, each installed with the S7 that comes first on the library path:
#   s7m   the source of s7v as is, for the S7 with S7-s4-dispatch.diff:
#         DBI's methods for its S7 generics are registered with `method<-` at top level,
#         so they are frozen into the installed package, S7 and S4 tables alike;
#   s7mo  as s7m, but DBI registers these methods in .onLoad instead;
#   s7mr  as s7m, plus a hook for the onLoad event of RSQLite and duckdb
#         that rebuilds the cached definitions of their classes against DBI's current classes.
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
    file.path(work, "src", "s7v"),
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

onload <- "  otel_cache_tracer()\n"

if (variant == "s7mo") {
  # Register DBI's own methods for its S7 generics at load time
  replace_block(
    "R/dbConnect_DBIConnector.R",
    'method(dbConnect, methods::getClass("DBIConnector")) <- dbConnect_DBIConnector',
    ""
  )
  replace_block(
    "R/dbGetQuery_DBIConnection_character.R",
    "method(dbGetQuery, list(DBIConnection, class_character)) <-\n  dbGetQuery_DBIConnection_character",
    ""
  )
  # R/zzz.R, ignored by R CMD build, and R/DBI-package.R both define .onLoad
  for (file in c("R/zzz.R", "R/DBI-package.R")) {
    replace_block(
      file,
      onload,
      paste0(
        onload,
        '  method(dbConnect, methods::getClass("DBIConnector")) <- dbConnect_DBIConnector\n',
        "  method(dbGetQuery, list(DBIConnection, class_character)) <-\n",
        "    dbGetQuery_DBIConnection_character\n"
      )
    )
  }
}

if (variant == "s7mr") {
  file.copy(file.path(here, "dbi-refresh.R"), file.path(dir, "R", "refresh.R"))
  for (file in c("R/zzz.R", "R/DBI-package.R")) {
    replace_block(
      file,
      onload,
      paste0(
        onload,
        '  for (pkg in c("RSQLite", "duckdb")) {\n',
        '    setHook(packageEvent(pkg, "onLoad"), function(pkgname, ...) refresh_classes(pkgname))\n',
        "  }\n"
      )
    )
  }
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
