# Run by foreign-copies.sh.
library(S7)
library(pkgG)
invisible(loadNamespace("pkgH"))
invisible(loadNamespace("pkgK"))
try_ <- function(label, expr) {
  res <- tryCatch(
    paste(format(expr), collapse = " "),
    error = function(e) paste("error:", strtrim(conditionMessage(e), 90))
  )
  cat("  ", label, ": ", res, "\n", sep = "")
}
for (cl in c("H", "H2", "K")) {
  pkg <- if (cl == "K") "pkgK" else "pkgH"
  cat("\n ", cl, "of", pkg, "\n")
  o <- new(cl, x = 1)
  try_(
    paste0("S4 method tables in ", pkg, "'s namespace"),
    sub(
      "^\\.__T__",
      "",
      grep("^\\.__T__", names(asNamespace(pkg)), value = TRUE)
    )
  )
  try_("existsMethod('g', cl)", existsMethod("g", cl))
  if (existsMethod("g", cl)) {
    try_(
      "the S4 method wraps the function in .local",
      grepl(
        ".local",
        paste(deparse(body(getMethod("g", cl)@.Data)), collapse = ""),
        fixed = TRUE
      )
    )
  }
  try_("g(o)", g(o))
  suppressMessages(
    method(g, getClass(cl)) <- function(x, ...) "new method in the session"
  )
  try_("g(o) after method<- in the session", g(o))
  try_("method(g, object = o)(o)", method(g, object = o)(o))
  method(g, getClass(cl)) <- NULL
  try_("g(o) after method<- NULL", g(o))
  try_("existsMethod('g', cl) after method<- NULL", existsMethod("g", cl))
}
