# Versions of R and of the R packages that the experiment uses,
# with where each came from.
# Usage: Rscript versions.R
cat(R.version.string, "\n", sep = "")
cat(utils::sessionInfo()$running, "\n", sep = "")
cat("Platform: ", R.version$platform, "\n", sep = "")
cat("\nLibraries:\n")
cat(paste0("  ", .libPaths()), sep = "\n")
cat("\n")

pkgs <- c(
  "adbi",
  "DBI",
  "DBItest",
  "adbcdrivermanager",
  "adbcsqlite",
  "adbcpostgresql",
  "nanoarrow",
  "arrow",
  "bit64",
  "blob",
  "withr",
  "testthat",
  "pkgload",
  "devtools",
  "lintr",
  "roxygen2",
  "covr",
  "RMariaDB"
)
for (pkg in pkgs) {
  desc <- suppressWarnings(packageDescription(pkg))
  if (!inherits(desc, "packageDescription")) {
    cat(pkg, ": not installed\n", sep = "")
    next
  }
  cat(
    pkg,
    " ",
    desc$Version,
    "\n  library: ",
    dirname(dirname(attr(desc, "file"))),
    if (!is.null(desc$Repository)) {
      paste0("\n  Repository: ", desc$Repository)
    },
    if (!is.null(desc$RemoteSha)) {
      paste0("\n  RemoteSha: ", substr(desc$RemoteSha, 1, 7))
    },
    if (!is.null(desc$Built)) {
      paste0("\n  Built: ", sub(";.*", "", desc$Built))
    },
    "\n",
    sep = ""
  )
}
