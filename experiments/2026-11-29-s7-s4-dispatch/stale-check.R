# Added to DBI by stale-build-dbi.R for the variants stamp, stampi and s7stamp.
# DBIObject carries a slot (S4) or property (S7) .dbi_abi whose default is `dbi_abi`.
# Installing a backend from source copies it with its default
# into the backend's class definitions, which the installed package keeps:
# an S4 class keeps it as a slot with a prototype, an S7 class in its properties.
# A backend installed against an older DBI has no such slot or property,
# or a smaller default once DBI raises `dbi_abi`.
dbi_abi <- 2L

# Classes that passed the check or are not DBI's, by package and name
backend_checked <- new.env(parent = emptyenv())

check_backend <- function(obj) {
  if (isS4(obj)) {
    cl <- class(obj)
    key <- paste0(attr(cl, "package"), "::", cl[[1]])
  } else if (inherits(obj, "S7_object")) {
    key <- class(obj)[[1]]
  } else {
    return(invisible())
  }
  if (!is.null(backend_checked[[key]])) {
    return(invisible())
  }
  if (isS4(obj)) {
    def <- methods::getClassDef(cl[[1]], package = attr(cl, "package"))
    # Only classes that extend DBI's classes
    if (is.null(def) || !methods::extends(def, "DBIObject")) {
      backend_checked[[key]] <- TRUE
      return(invisible())
    }
    package <- def@package
    stamp <- if (".dbi_abi" %in% names(def@slots)) {
      attr(def@prototype, ".dbi_abi", exact = TRUE)
    }
  } else {
    if (
      !inherits(obj, "DBIObject") || !requireNamespace("S7", quietly = TRUE)
    ) {
      backend_checked[[key]] <- TRUE
      return(invisible())
    }
    class <- S7::S7_class(obj)
    package <- if (is.null(class@package)) "(unknown)" else class@package
    stamp <- class@properties[[".dbi_abi"]]$default
  }
  if (is.null(stamp) || stamp < dbi_abi) {
    stale_backend(package, key)
  }
  backend_checked[[key]] <- TRUE
  invisible()
}

stale_backend <- function(package, class) {
  action <- getOption(
    "DBI.stale_backend",
    Sys.getenv("R_DBI_STALE_BACKEND", "error")
  )
  if (identical(action, "none")) {
    return(invisible())
  }
  msg <- paste0(
    "Package '",
    package,
    "' was installed against an older version of DBI ",
    "and must be reinstalled for DBI ",
    format(utils::packageVersion("DBI")),
    ": its class '",
    class,
    "' lacks DBI's current class layout.\n",
    "Update or reinstall it, e.g. with install.packages(\"",
    package,
    "\")."
  )
  if (identical(action, "warn")) {
    warning(warningCondition(msg, class = "DBI_stale_backend", call = NULL))
  } else {
    msg <- paste0(
      msg,
      "\nSet options(DBI.stale_backend = \"warn\") or \"none\" to continue at your own risk."
    )
    stop(errorCondition(msg, class = "DBI_stale_backend", call = NULL))
  }
}
