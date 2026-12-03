# Builds the DBI variant s7stamph: s7stamp of stale-build-dbi.R plus dbiDefineBackend() from define-backend.R,
# or s7stamph3: the same with the stamp raised to 3.
# Usage: R_LIBS=$WORK/lib/S7m Rscript load-more-build-dbi.R [s7stamph|s7stamph3]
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
variant <- c(commandArgs(TRUE), "s7stamph")[[1]]
dir <- file.path(work, "src", variant)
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
if (variant == "s7stamph3") {
  for (file in c("R/01-DBIObject.R", "R/stale-check.R")) {
    path <- file.path(dir, file)
    text <- readLines(path)
    hits <- grepl("default = 2L|^dbi_abi <- 2L", text)
    stopifnot(sum(hits) == 1)
    text[hits] <- sub("2L", "3L", text[hits])
    writeLines(text, path)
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
