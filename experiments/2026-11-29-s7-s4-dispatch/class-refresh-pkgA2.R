# pkgA 2.0: A gains a slot with a prototype and a superclass.
setClass("Base", representation("VIRTUAL"))
setClass(
  "A",
  representation("VIRTUAL", x = "numeric", y = "character"),
  contains = "Base",
  prototype = prototype(y = "from pkgA 2.0")
)

# Rebuilds the cached definition of a subclass of A from another package,
# whose stored definition was completed against an older A.
# Its own slots are those of the stored definition that A does not have now;
# a slot that an older A had and the current one dropped would stay.
# Runs after that package's namespace is sealed, so it replaces only the
# definition in the methods package's class cache, not the namespace's copy.
refresh_subclass <- function(class, package) {
  old <- getClassDef(class, package = package)
  direct <- names(Filter(function(e) e@distance == 1, old@contains))
  inherited <- unique(unlist(lapply(direct, function(s) {
    names(getClass(s)@slots)
  })))
  own <- setdiff(names(old@slots), inherited)
  proto <- as.list(attributes(old@prototype))
  proto <- proto[intersect(own, names(proto))]
  env <- new.env(parent = asNamespace(package))
  setClass(
    class,
    slots = old@slots[own],
    contains = direct,
    prototype = do.call(prototype, proto),
    where = env,
    package = package
  )
  invisible(getClassDef(class, package = package))
}

.onLoad <- function(libname, pkgname) {
  if (identical(Sys.getenv("PKGA_REFRESH"), "true")) {
    setHook(
      packageEvent("pkgB", "onLoad"),
      function(...) refresh_subclass("B", "pkgB")
    )
  }
}
