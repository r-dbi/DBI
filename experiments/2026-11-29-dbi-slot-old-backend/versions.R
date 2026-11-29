# Versions and installation records of DBI and the two backends in the experiment's library.
# Usage: Rscript versions.R
source(file.path(
  dirname(sub(
    "^--file=",
    "",
    grep("^--file=", commandArgs(FALSE), value = TRUE)
  )),
  "helpers.R"
))

p(R.version.string)
p(packageVersion("methods"))
p(.libPaths())
for (pkg in c("DBI", "minibackend", "minicopy", "RSQLite")) {
  desc <- packageDescription(pkg)
  cat(
    "\n",
    pkg,
    " ",
    desc$Version,
    "\n  library: ",
    dirname(dirname(attr(desc, "file"))),
    "\n  built: ",
    desc$Built,
    "\n  installed from: source",
    if (!is.null(desc$RemoteSha)) {
      paste0(" at git ", substr(desc$RemoteSha, 1, 7))
    },
    if (!is.null(desc$Repository)) {
      paste0(", Repository field: ", desc$Repository)
    },
    if (!is.null(desc$Packaged)) {
      paste0("\n  packaged: ", sub(";.*", "", desc$Packaged))
    },
    "\n",
    sep = ""
  )
}
