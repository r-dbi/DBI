# Added to DBI by stale-build-dbi.R for the variants stamp and stampi.
# DBIObject carries a slot .dbi_abi whose prototype is `dbi_abi`.
# Installing a backend from source copies the slot and its prototype
# into the backend's class definitions, which the installed package keeps:
# a backend installed against an older DBI has no such slot,
# or a smaller value in its prototype once DBI raises `dbi_abi`.
dbi_abi <- 2L

# Classes that passed the check, by package and name
backend_checked <- new.env(parent = emptyenv())

check_backend <- function(obj) {
  if (!isS4(obj)) {
    return(invisible())
  }
  cl <- class(obj)
  key <- paste0(attr(cl, "package"), "::", cl[[1]])
  if (!is.null(backend_checked[[key]])) {
    return(invisible())
  }
  def <- methods::getClassDef(cl[[1]], package = attr(cl, "package"))
  stamp <- if (".dbi_abi" %in% names(def@slots)) {
    attr(def@prototype, ".dbi_abi", exact = TRUE)
  }
  if (is.null(stamp) || stamp < dbi_abi) {
    stale_backend(def@package, def@className)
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
