# Builds the DBI variant s7stamph: s7stamp of stale-build-dbi.R plus dbiDefineBackend() from define-backend.R.
# Usage: R_LIBS=$WORK/lib/S7m Rscript load-more-build-dbi.R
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
dir <- file.path(work, "src", "s7stamph")
unlink(dir, recursive = TRUE)
dir.create(dir, recursive = TRUE)
file.copy(
  list.files(
    file.path(work, "src", "s7stamp"),
    full.names = TRUE,
    all.files = TRUE,
    no.. = TRUE
  ),
  dir,
  recursive = TRUE
)
file.copy(
  file.path(here, "define-backend.R"),
  file.path(dir, "R", "define-backend.R")
)
cat(
  "export(dbiDefineBackend)\n",
  file = file.path(dir, "NAMESPACE"),
  append = TRUE
)
lib <- file.path(work, "lib", "s7stamph")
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
