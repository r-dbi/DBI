# Run by foreign-copies.sh.
library(S7)
library(pkgG)
invisible(loadNamespace("pkgH"))
try_ <- function(label, expr) {
  res <- tryCatch(
    paste(format(expr), collapse = " "),
    error = function(e) paste("error:", strtrim(conditionMessage(e), 90))
  )
  cat("  ", label, ": ", res, "\n", sep = "")
}
h <- new("H", x = 1)
try_(
  "S4 method tables in pkgH's namespace",
  sub(
    "^\\.__T__",
    "",
    grep("^\\.__T__", names(asNamespace("pkgH")), value = TRUE)
  )
)
try_("g(h)", g(h))
try_("existsMethod('g', 'H')", existsMethod("g", "H"))
method(g, getClass("H")) <- function(x, ...) "new method in the session"
try_("g(h) after method<- in the session", g(h))
try_("method(g, object = h)(h)", method(g, object = h)(h))
method(g, getClass("H")) <- NULL
try_("g(h) after method<- NULL", g(h))
try_("existsMethod('g', 'H') after method<- NULL", existsMethod("g", "H"))
