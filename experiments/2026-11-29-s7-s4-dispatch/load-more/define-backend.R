# Added to DBI by load-more-build-dbi.R for the variant s7stamph: the helper sketched in the README.
# A backend calls it from .onLoad with a function that defines its classes and methods.
# It first puts DBI's own definitions of its classes back into the methods package's class cache
# where another backend has replaced them with copies that it froze at installation,
# so that the backend's classes are completed against DBI's current classes.
dbiDefineBackend <- function(define, where = topenv(parent.frame())) {
  restore_dbi_classes()
  define(where)
  invisible()
}

# Restores a cached definition only if its slots differ from DBI's own, as a stale copy's do,
# and keeps the superclasses and subclasses that the cache has recorded since,
# such as other packages' class unions and subclasses.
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
    cached <- table[[name]]
    if (is.list(cached)) {
      cached <- cached[["DBI"]]
    }
    if (is.null(own) || is.null(cached) || identical(cached@slots, own@slots)) {
      next
    }
    restored <- own
    restored@contains <- cached@contains
    restored@subclasses <- cached@subclasses
    assign(name, restored, envir = table)
  }
}
