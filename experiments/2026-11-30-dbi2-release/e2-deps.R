# Installs the dependencies of the packages in e2-packages.txt, hard and suggested,
# from the default repositories into a library of their own, as binaries where the repository has them.
# Removes the packages of e2-packages.txt and DBI from it again, as e2-survey.sh builds those.
# Run as: Rscript e2-deps.R <library> <directory with the source tarballs>
args <- commandArgs(TRUE)
lib <- args[[1]]
dl <- args[[2]]
here <- dirname(normalizePath(sub(
  "^--file=",
  "",
  grep("^--file=", commandArgs(FALSE), value = TRUE)
)))
pv <- read.table(file.path(here, "e2-packages.txt"), comment.char = "#")
pk <- pv[[1]]
tmp <- tempfile()
fields <- c("Depends", "Imports", "LinkingTo", "Suggests")
all <- character()
for (i in seq_along(pk)) {
  untar(
    file.path(dl, paste0(pk[[i]], "_", pv[[2]][[i]], ".tar.gz")),
    files = file.path(pk[[i]], "DESCRIPTION"),
    exdir = tmp
  )
  d <- read.dcf(file.path(tmp, pk[[i]], "DESCRIPTION"))
  for (f in intersect(fields, colnames(d))) {
    all <- c(
      all,
      trimws(sub("\\(.*\\)", "", strsplit(gsub("\n", " ", d[1, f]), ",")[[1]]))
    )
  }
}
base <- rownames(installed.packages(priority = "base"))
all <- setdiff(unique(all), c("R", base, "DBI", pk))
dir.create(lib, recursive = TRUE, showWarnings = FALSE)
.libPaths(c(lib, .libPaths()))
todo <- setdiff(all, rownames(installed.packages()))
if (length(todo) > 0) {
  install.packages(todo, lib = lib, Ncpus = 4)
}
drop <- intersect(list.files(lib), c(pk, "DBI"))
cat("removed from the library:", drop, "\n")
unlink(file.path(lib, drop), recursive = TRUE)
cat("not available:", setdiff(all, rownames(installed.packages())), "\n")
