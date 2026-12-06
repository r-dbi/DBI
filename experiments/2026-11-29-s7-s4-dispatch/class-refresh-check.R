# Loads pkgB, with whichever pkgA comes first on the library path,
# and reports what its class B looks like. Run by class-refresh.sh.
try_ <- function(label, expr) {
  res <- tryCatch(
    paste(format(expr), collapse = " "),
    error = function(e) paste("error:", strtrim(conditionMessage(e), 100))
  )
  cat("  ", label, ": ", res, "\n", sep = "")
}
invisible(withCallingHandlers(
  loadNamespace("pkgB"),
  warning = function(w) {
    cat("  warning while loading:", conditionMessage(w), "\n")
  },
  message = function(m) cat("  message while loading:", conditionMessage(m))
))
library(methods)
cat("  pkgA", format(packageVersion("pkgA")), "\n")
try_("slots of A", names(getClass("A")@slots))
try_(
  "slots of B, namespace copy",
  names(get(".__C__B", asNamespace("pkgB"))@slots)
)
try_("slots of B, getClass()", names(getClass("B")@slots))
try_("superclasses of B, getClass()", names(getClass("B")@contains))
try_("extends('B', 'Base')", extends("B", "Base"))
b <- pkgB::new_B()
try_("new() in pkgB: slots of the object", names(attributes(b)))
try_("b@y", b@y)
try_("is(b, 'A')", is(b, "A"))
try_("is(b, 'Base')", is(b, "Base"))
try_("validObject(b)", {
  validObject(b)
  "valid"
})
invisible(setGeneric("describe", function(x) standardGeneric("describe")))
setMethod("describe", "Base", function(x) "method for Base")
setMethod("describe", "ANY", function(x) "method for ANY")
try_("describe(b), with methods for Base and ANY", describe(b))
