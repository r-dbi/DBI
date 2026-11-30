# Time to load one backend's namespace, DBI and S7 being loaded already,
# with whichever copies come first on the library path. Prints the elapsed seconds.
# Run as: R_LIBS=... Rscript load-time.R <package>
pkg <- commandArgs(TRUE)[[1]]
invisible(loadNamespace("DBI"))
if (nzchar(system.file(package = "S7"))) {
  invisible(loadNamespace("S7"))
}
cat(system.time(loadNamespace(pkg))[["elapsed"]], "\n")
