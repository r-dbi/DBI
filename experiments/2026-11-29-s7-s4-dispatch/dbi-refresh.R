# Added to DBI by build-dbi.R for the variant s7mr.
# Rebuilds the cached definitions of a backend's classes that extend DBIObject,
# so that they inherit the slots, prototype and superclasses of DBI's current classes,
# not those of the DBI the backend was installed against.
# Runs from a hook for the backend's onLoad event, after its namespace is sealed,
# so it replaces only the definitions in the methods package's class cache.
refresh_classes <- function(package) {
  ns <- asNamespace(package)
  classes <- sub("^\\.__C__", "", grep("^\\.__C__", names(ns), value = TRUE))
  defs <- lapply(classes, methods::getClassDef, package = package)
  keep <- vapply(defs, methods::extends, logical(1), "DBIObject")
  defs <- defs[keep]
  # Superclasses first
  defs <- defs[order(vapply(defs, function(d) length(d@contains), integer(1)))]
  for (old in defs) {
    refresh_class(old, package, ns)
  }
}

refresh_class <- function(old, package, ns) {
  direct <- names(Filter(function(e) e@distance == 1, old@contains))
  inherited <- unique(unlist(lapply(direct, function(s) {
    names(methods::getClass(s)@slots)
  })))
  own <- setdiff(names(old@slots), inherited)
  proto <- as.list(attributes(old@prototype))
  proto <- proto[intersect(own, names(proto))]
  methods::setClass(
    old@className,
    slots = old@slots[own],
    contains = c(direct, if (methods::isVirtualClass(old)) "VIRTUAL"),
    prototype = do.call(methods::prototype, proto),
    validity = old@validity,
    where = new.env(parent = ns),
    package = package
  )
}
