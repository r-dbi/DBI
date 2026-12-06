# When could DBI check? What a session has loaded when DBI's .onLoad runs for a backend's import,
# what it costs to find DBI's reverse dependencies among the installed packages, as a hook on each backend's load would need,
# and what DBI's backend check costs at its first scan and afterwards.
# Run as: R_LIBS=... Rscript e3-when.R
setHook(packageEvent("DBI", "onLoad"), function(...) {
  cat(
    "loaded when DBI's .onLoad has run:",
    setdiff(
      loadedNamespaces(),
      c(
        "base",
        "methods",
        "utils",
        "stats",
        "graphics",
        "grDevices",
        "datasets",
        "compiler",
        "tools"
      )
    ),
    "\n"
  )
})
invisible(loadNamespace("RSQLite"))
cat(
  "loaded after loadNamespace(\"RSQLite\"):",
  intersect(loadedNamespaces(), c("DBI", "RSQLite")),
  "\n"
)
t <- system.time(ip <- installed.packages())[["elapsed"]]
rd <- tools::package_dependencies(
  "DBI",
  db = ip,
  reverse = TRUE,
  which = c("Depends", "Imports", "LinkingTo")
)[[1]]
cat(
  "installed.packages() over",
  nrow(ip),
  "installed packages:",
  t,
  "s;",
  length(rd),
  "of them import or depend on DBI\n"
)
for (p in c("dbplyr", "pool", "sf")) {
  suppressPackageStartupMessages(loadNamespace(p))
}
n <- length(loadedNamespaces())
if (exists("check_backends", asNamespace("DBI"))) {
  check <- get("check_backends", asNamespace("DBI"))
  t1 <- system.time(check())[["elapsed"]]
  cat("first check_backends() with", n, "namespaces loaded:", t1, "s\n")
  print(bench::mark(
    `check_backends(), nothing loaded since` = check(),
    min_iterations = 20000
  )[, c("expression", "min", "median")])
  options(DBI.backend_check = "none")
  print(bench::mark(
    `check_backends(), DBI.backend_check = "none"` = check(),
    min_iterations = 20000
  )[, c("expression", "min", "median")])
  options(DBI.backend_check = NULL)
  print(bench::mark(
    `empty function` = (function() invisible())(),
    min_iterations = 20000
  )[, c("expression", "min", "median")])
}
