# Added to DBI by load-more-build-dbi.R for the variant s7stamph: the helper sketched in the README.
# A backend calls it from .onLoad with a function that defines its classes and methods.
# It first puts DBI's own definitions of its classes back into the methods package's class cache,
# which another backend may have replaced with copies that it froze at installation,
# so that the backend's classes are completed against DBI's current classes.
dbiDefineBackend <- function(define, where = topenv(parent.frame())) {
  restore_dbi_classes()
  define(where)
  invisible()
}

restore_dbi_classes <- function() {
  table <- get(".classTable", envir = asNamespace("methods"))
  ns <- asNamespace("DBI")
  for (name in c(
    "DBIObject",
    "DBIDriver",
    "DBIConnection",
    "DBIResult",
    "DBIResultArrow"
  )) {
    own <- get0(paste0(".__C__", name), envir = ns, inherits = FALSE)
    if (!is.null(own) && !identical(table[[name]], own)) {
      assign(name, own, envir = table)
    }
  }
}
