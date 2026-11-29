# Question 2: S4 classes, `dbConnect()` and `dbDisconnect()` as S7 generics
# (DBI variant s7gen).
# Builds two tiny backends in a temporary directory and installs them against that variant:
# - `viaimport` uses `import(DBI)` and `setMethod()`, as RSQLite and duckdb do;
# - `vias7` registers its methods with `S7::method<-` and `S7_on_load()`.
# Run as: R_LIBS=$WORK/lib/s7gen Rscript generics-s7.R
work <- Sys.getenv(
  "WORK",
  file.path(
    if (nzchar(Sys.getenv("TMPDIR"))) Sys.getenv("TMPDIR") else "/tmp",
    "s7-795"
  )
)
lib <- file.path(work, "lib", "generics-s7")
unlink(lib, recursive = TRUE)
dir.create(lib, recursive = TRUE)
stopifnot(inherits(DBI::dbConnect, "S7_generic"))

make_pkg <- function(name, imports, namespace, code) {
  dir <- file.path(tempdir(), name)
  dir.create(file.path(dir, "R"), recursive = TRUE)
  writeLines(
    c(
      paste0("Package: ", name),
      "Version: 0.0.1",
      "Title: Probe",
      "Description: Probe.",
      "License: CC0",
      "Authors@R: person('A', 'Probe', email = 'probe@example.com', role = c('aut', 'cre'))",
      paste0("Imports: ", imports)
    ),
    file.path(dir, "DESCRIPTION")
  )
  writeLines(namespace, file.path(dir, "NAMESPACE"))
  writeLines(code, file.path(dir, "R", "code.R"))
  cat("\n## install", name, "\n")
  out <- system2(
    file.path(R.home("bin"), "R"),
    c("CMD", "INSTALL", paste0("--library=", lib), dir),
    stdout = TRUE,
    stderr = TRUE
  )
  cat(
    grep(
      "Error|error|Warning|warning|DONE|Creating|generic",
      out,
      value = TRUE
    ),
    sep = "\n"
  )
}

# Each package gets its own class names: two S4 classes of the same name in two packages
# confuse the lookup with methods::getClass(class(x)) that S7 uses for S4 dispatch.
classes <- function(p) {
  c(
    sprintf('setClass("%sDriver", contains = "DBIDriver")', p),
    sprintf(
      'setClass("%sConnection", contains = "DBIConnection", slots = c(x = "numeric"))',
      p
    ),
    sprintf("P <- function() new('%sDriver')", p)
  )
}

make_pkg(
  "viaimport",
  "DBI, methods",
  c(
    "import(methods)",
    "import(DBI)",
    "export(P)",
    "exportClasses(ImpDriver, ImpConnection)",
    "exportMethods(dbConnect, dbDisconnect)"
  ),
  c(
    classes("Imp"),
    'setMethod("dbConnect", "ImpDriver", function(drv, ...) new("ImpConnection", x = 1))',
    'setMethod("dbDisconnect", "ImpConnection", function(conn, ...) invisible(TRUE))'
  )
)

make_pkg(
  "vias7",
  "DBI, methods, S7",
  c(
    "import(methods)",
    "import(DBI)",
    "export(P)",
    "exportClasses(S7mDriver, S7mConnection)"
  ),
  c(
    classes("S7m"),
    'S7::method(dbConnect, methods::getClass("S7mDriver")) <- function(drv, ...) new("S7mConnection", x = 1)',
    'S7::method(dbDisconnect, methods::getClass("S7mConnection")) <- function(conn, ...) invisible(TRUE)',
    ".onLoad <- function(libname, pkgname) S7::S7_on_load()",
    "S7::S7_on_build()"
  )
)

.libPaths(c(lib, .libPaths()))
for (pkg in c("viaimport", "vias7")) {
  cat("\n## use", pkg, "\n")
  r <- tryCatch(
    {
      loadNamespace(pkg)
      drv <- getExportedValue(pkg, "P")()
      con <- DBI::dbConnect(drv)
      paste0(
        "DBI::dbConnect() returns ",
        class(con),
        "; DBI::dbGetQuery() method: ",
        tryCatch(
          format(selectMethod(
            DBI::dbGetQuery,
            signature(class(con), "character")
          )@defined[[1]]),
          error = function(e) "none"
        ),
        "; DBI::dbDisconnect(): ",
        DBI::dbDisconnect(con),
        "; ",
        pkg,
        "::dbConnect is ",
        class(get("dbConnect", asNamespace(pkg)))[[1]]
      )
    },
    error = function(e) paste("error:", conditionMessage(e))
  )
  cat(r, "\n")
}
