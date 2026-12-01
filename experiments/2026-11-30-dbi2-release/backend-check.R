# Added to DBI by build-dbi2.R for the 2.0.0 candidate `v2` and every variant built from it.
# A backend conforms when its installed package holds no class definitions frozen at installation
# that extend DBI's classes, and no frozen copies of DBI's classes.
# It then defines its classes and methods when it loads, for example with dbiDefineBackend(),
# and they follow DBI's current classes without reinstalling.
# Frozen means stored in the package's lazy-load database, which R CMD INSTALL writes,
# so a fresh source install of a backend that defines its classes at top level is refused too.
# For S4, that is a class definition `.__C__<name>` in that database.
# For S7, it is an S7 class object in the namespace whose parent chain reaches one of DBI's classes
# through a copy instead of DBI's own class object; only packages that import S7 are scanned for these.
# A package loaded with pkgload::load_all() has no lazy-load database: its code was just sourced,
# so its classes are current and it passes.

dbi_base_classes <- c(
  "DBIObject",
  "DBIDriver",
  "DBIConnection",
  "DBIResult",
  "DBIResultArrow"
)

# Status of each namespace checked so far: the namespace and the names of its frozen classes,
# character(0) when it conforms
backend_status <- new.env(parent = emptyenv())
# The loaded namespaces at the last scan, to skip the scan when none was loaded, unloaded or reloaded since
backend_scan <- new.env(parent = emptyenv())
backend_scan$envs <- list()

# dbiDefineBackend() and restore_dbi_classes() come from load-more/define-backend.R
# of the record 2026-11-29-s7-s4-dispatch, which build-dbi2.R copies next to this file.

# The classes that a namespace froze at installation and that extend DBI's classes or copy them
frozen_dbi_classes <- function(pkg) {
  if (
    pkg %in% c("DBI", "methods", "base") || isBaseNamespace(asNamespace(pkg))
  ) {
    return(character())
  }
  path <- getNamespaceInfo(pkg, "path")
  rdx <- file.path(path, "R", paste0(pkg, ".rdx"))
  if (!file.exists(rdx)) {
    # No lazy-load database, as with pkgload::load_all(): nothing frozen
    return(character())
  }
  all_vars <- names(readRDS(rdx)$variables)
  vars <- all_vars[startsWith(all_vars, ".__C__")]
  ns <- asNamespace(pkg)
  hits <- character()
  for (var in vars) {
    def <- get0(var, envir = ns, inherits = FALSE)
    if (!methods::is(def, "classRepresentation")) {
      next
    }
    name <- substring(var, 7)
    copy <- name %in% dbi_base_classes && identical(def@package, "DBI")
    if (copy || any(names(def@contains) %in% dbi_base_classes)) {
      hits <- c(hits, name)
    }
  }
  if ("S7" %in% names(getNamespaceImports(ns))) {
    hits <- c(
      hits,
      frozen_s7_classes(ns, all_vars[!startsWith(all_vars, ".__")])
    )
  }
  hits
}

frozen_s7_classes <- function(ns, vars) {
  dbi <- asNamespace("DBI")
  hits <- character()
  for (var in vars) {
    class <- get0(var, envir = ns, inherits = FALSE)
    while (inherits(class, "S7_class")) {
      name <- attr(class, "name", exact = TRUE)
      if (name %in% dbi_base_classes) {
        if (!identical(class, get0(name, envir = dbi, inherits = FALSE))) {
          hits <- c(hits, var)
        }
        break
      }
      class <- attr(class, "parent", exact = TRUE)
    }
  }
  hits
}

# Checks the namespaces loaded since the last call.
# Runs in dbConnect() and dbDriver(): a backend's namespace has loaded by then,
# and so has any package that extends a backend's classes and was loaded before.
check_backends <- function() {
  action <- backend_check_action()
  if (identical(action, "none")) {
    return(invisible())
  }
  loaded <- loadedNamespaces()
  envs <- lapply(loaded, getNamespace)
  if (identical(envs, backend_scan$envs)) {
    return(invisible())
  }
  for (i in seq_along(loaded)) {
    pkg <- loaded[[i]]
    status <- backend_status[[pkg]]
    if (is.null(status) || !identical(status$ns, envs[[i]])) {
      status <- list(ns = envs[[i]], classes = frozen_dbi_classes(pkg))
      backend_status[[pkg]] <- status
      if (length(status$classes) > 0) {
        refuse_backend(pkg, status$classes, action)
      }
    }
  }
  backend_scan$envs <- envs
  invisible()
}

backend_check_action <- function() {
  getOption("DBI.backend_check", Sys.getenv("R_DBI_BACKEND_CHECK", "error"))
}

refuse_backend <- function(pkg, classes, action) {
  msg <- paste0(
    "Package '",
    pkg,
    "' defines classes that extend DBI's classes when it is installed",
    " instead of when it loads: ",
    paste(classes, collapse = ", "),
    ".\n",
    "DBI ",
    format(utils::packageVersion("DBI")),
    " requires these classes to be defined when the package loads,",
    " so that they follow DBI's current classes.\n",
    "Update '",
    pkg,
    "', or see the migration guide for backends:",
    " https://dbi.r-dbi.org/articles/backend-load-time.html"
  )
  if (identical(action, "warn")) {
    warning(warningCondition(
      msg,
      class = "DBI_frozen_backend",
      call = NULL
    ))
  } else {
    # Check again next time, so the error repeats until the package is updated
    rm(list = pkg, envir = backend_status)
    backend_scan$envs <- list()
    stop(errorCondition(
      paste0(
        msg,
        "\nSet options(DBI.backend_check = \"warn\") or \"none\",",
        " or the environment variable R_DBI_BACKEND_CHECK, to continue at your own risk."
      ),
      class = "DBI_frozen_backend",
      call = NULL
    ))
  }
}
