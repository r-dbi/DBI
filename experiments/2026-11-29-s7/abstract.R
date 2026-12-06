# Question 1: S7 dispatch, S7_inherits() and prop() on objects of an S4 subclass of an S7 class,
# for an abstract and a concrete S7 class, as DBI's base classes are abstract (virtual).
# Each case runs in a process of its own with a time limit of 5 s, because prop() did not return in one.
# Run as: Rscript abstract.R
for (abstract in c(TRUE, FALSE)) {
  for (what in c("method dispatch", "S7_inherits()", "prop()")) {
    expr <- switch(
      what,
      "method dispatch" = "{ g <- new_generic('g', 'x'); method(g, B) <- function(x) 'found'; g(y) }",
      "S7_inherits()" = "S7_inherits(y, B)",
      "prop()" = "prop(y, 'a')"
    )
    code <- sprintf(
      "library(S7)
      B <- new_class('B', abstract = %s, properties = list(a = class_numeric))
      S4_register(B)
      setClass('C4', contains = S4_contains(B))
      y <- new('C4', a = 1)
      cat(tryCatch(format(%s), error = function(e) paste('error:', conditionMessage(e))))",
      abstract,
      expr
    )
    out <- suppressWarnings(system2(
      "timeout",
      c("5", file.path(R.home("bin"), "Rscript"), "-e", shQuote(code)),
      stdout = TRUE,
      stderr = TRUE
    ))
    res <- if (identical(attr(out, "status"), 124L)) {
      "did not return within 5 s"
    } else {
      paste(out, collapse = " ")
    }
    cat(sprintf("abstract = %s, %s: %s\n", abstract, what, res))
  }
}
