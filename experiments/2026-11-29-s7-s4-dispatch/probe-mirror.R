# Which method a generic made with S4_generic() calls, and what S7 and S4 tools report,
# with whichever S7 comes first on the library path: the vendored S7 or the S7 with S7-s4-dispatch.diff.
# Run as: R_LIBS=$WORK/lib/<S7 library> Rscript probe-mirror.R
library(S7)
try_ <- function(label, expr) {
  res <- withCallingHandlers(
    tryCatch(
      paste(format(expr), collapse = " "),
      error = function(e) paste("error:", strtrim(conditionMessage(e), 100))
    ),
    message = function(m) {
      cat(
        "  (message: ",
        strtrim(trimws(conditionMessage(m)), 160),
        ")\n",
        sep = ""
      )
      invokeRestart("muffleMessage")
    }
  )
  cat("  ", label, ": ", res, "\n", sep = "")
}
s7_says <- function(generic, ...) {
  args <- list(...)
  object <- if (length(args) == 1) args[[1]] else args
  m <- tryCatch(method(generic, object = object), error = function(e) NULL)
  if (is.null(m)) {
    return("no method")
  }
  paste(vapply(m@signature, S7:::class_desc, character(1)), collapse = ", ")
}
cat(
  "S7",
  format(packageVersion("S7")),
  "from",
  basename(dirname(find.package("S7"))),
  "\n"
)

setClass("Parent", representation("VIRTUAL"))
setClass("Child", contains = "Parent")
setClass("GrandChild", contains = "Child")
child <- new("Child")
grandchild <- new("GrandChild")
Base7 <- new_class("Base7", abstract = TRUE)
S4_register(Base7)
Reg7 <- new_class("Reg7", parent = Base7)
S4_register(Reg7)
Unreg7 <- new_class("Unreg7", parent = Base7)

cat("\n## Single dispatch\n")
S4_generic(new_generic("f", "x"))
method(f, getClass("Parent")) <- function(x, ...) "S7 method for Parent"
method(f, Base7) <- function(x, ...) "S7 method for Base7"
method(f, Unreg7) <- function(x, ...) "S7 method for Unreg7"
method(f, class_integer) <- function(x, ...) "S7 method for integer"
method(f, class_double) <- function(x, ...) "S7 method for double"
method(f, class_list) <- function(x, ...) "S7 method for list"
method(f, new_union(class_character, class_logical)) <- function(x, ...) {
  "S7 method for character or logical (a union)"
}
try_("f(child)", f(child))
try_("f(Reg7()), registered S7 class", f(Reg7()))
try_("f(Unreg7()), S7 class not registered with S4", f(Unreg7()))
try_("f(1L)", f(1L))
try_("f(1.5)", f(1.5))
try_("f(TRUE)", f(TRUE))
try_("f(data.frame()), S7 says", s7_says(f, data.frame()))
try_("f(data.frame())", f(data.frame()))
try_("f(factor('a')), S7 says", s7_says(f, factor("a")))
try_("f(factor('a'))", f(factor("a")))
cat("  showMethods('f', inherited = FALSE):\n")
out <- capture.output(showMethods("f", inherited = FALSE))
cat(paste0("    ", out[nzchar(out)]), sep = "\n")
try_("existsMethod('f', 'Parent')", existsMethod("f", "Parent"))
try_("existsMethod('f', 'Base7')", existsMethod("f", "Base7"))
try_(
  "selectMethod('f', 'GrandChild')@defined",
  selectMethod("f", "GrandChild")@defined[[1]]
)

cat("\n## A method registered before S4_generic()\n")
k <- new_generic("k", "x")
method(k, getClass("Parent")) <- function(x, ...) "S7 method for Parent"
S4_generic(k)
try_("existsMethod('k', 'Parent')", existsMethod("k", "Parent"))
try_("k(child)", k(child))

cat("\n## Classes registered with S4 after their methods\n")
Late7 <- new_class("Late7", parent = Base7)
method(f, Late7) <- function(x, ...) "S7 method for Late7"
S4_register(Late7)
try_("f(Late7()), S4_register() after method<-", f(Late7()))
try_("method(f, object = Late7())", s7_says(f, Late7()))
try_("existsMethod('f', 'Late7')", existsMethod("f", "Late7"))
method(f, new_S3_class("lateS3")) <- function(x, ...) "S7 method for lateS3"
S4_register(new_S3_class(c("lateS3", "list")))
try_(
  "f(<lateS3>), S4_register() of the S3 class after method<-",
  f(structure(list(), class = c("lateS3", "list")))
)
method(f, new_S3_class("lateS3b")) <- function(x, ...) "S7 method for lateS3b"
setOldClass(c("lateS3b", "list"))
try_(
  "f(<lateS3b>), setOldClass() after method<-",
  f(structure(list(), class = c("lateS3b", "list")))
)
try_(
  "method(f, object = <lateS3b>)",
  s7_says(f, structure(list(), class = c("lateS3b", "list")))
)
try_("time per S4_register() of a new class, with these generics linked", {
  n <- 20
  classes <- lapply(seq_len(n), function(i) {
    new_class(paste0("Many", i), parent = Base7)
  })
  t <- system.time(
    for (cl in classes) {
      S4_register(cl)
    }
  )[["elapsed"]]
  sprintf("%.1f ms", 1000 * t / n)
})

cat("\n## A method registered with setMethod() for the same signature\n")
setClass("Other", representation("VIRTUAL"))
setClass("OtherChild", contains = "Other")
setMethod("f", "Other", function(x, ...) "S4 method for Other")
method(f, getClass("Other")) <- function(x, ...) "S7 method for Other"
try_(
  "f(new('OtherChild')) after setMethod() and method<-",
  f(new("OtherChild"))
)
method(f, getClass("Other")) <- NULL
try_("f(new('OtherChild')) after method<- NULL", f(new("OtherChild")))
try_("existsMethod('f', 'Other')", existsMethod("f", "Other"))
setClass("Shared", representation("VIRTUAL"))
setClass("SharedChild", contains = "Shared")
shared <- function(x, ...) {
  "the same function, registered with setMethod() and method<-"
}
setMethod("f", "Shared", shared)
method(f, getClass("Shared")) <- shared
method(f, getClass("Shared")) <- NULL
try_(
  "f(new('SharedChild')) after both and method<- NULL",
  f(new("SharedChild"))
)
setClass("Equal", representation("VIRTUAL"))
setClass("EqualChild", contains = "Equal")
setMethod("f", "Equal", function(x, ...) "equal text")
method(f, getClass("Equal")) <- function(x, ...) "equal text"
method(f, getClass("Equal")) <- function(x, ...) "S7 replacement"
try_(
  "f(new('EqualChild')), setMethod() equal in value to an S7 method, after a second method<-",
  f(new("EqualChild"))
)

cat("\n## A method registered with setMethod() for a less specific class\n")
setMethod("f", "Base7", function(x, ...) "S4 method for Base7")
try_("f(Reg7()), S7 method for Reg7 too", {
  method(f, Reg7) <- function(x, ...) "S7 method for Reg7"
  f(Reg7())
})
try_("method(f, object = Reg7())", s7_says(f, Reg7()))

cat("\n## Unregistering a method\n")
method(f, getClass("Parent")) <- NULL
try_("f(child) after method(f, Parent) <- NULL", f(child))
try_("existsMethod('f', 'Parent')", existsMethod("f", "Parent"))

cat("\n## super() and callNextMethod()\n")
S4_generic(new_generic("g", "x"))
method(g, getClass("Parent")) <- function(x, ...) "S7 method for Parent"
method(g, getClass("Child")) <- function(x, ...) {
  paste("S7 method for Child, then", g(super(x, to = getClass("Parent"))))
}
setMethod("g", "GrandChild", function(x, ...) {
  paste("S4 method for GrandChild, then", callNextMethod())
})
try_("g(child): S7 method that calls super()", g(child))
try_("g(grandchild): S4 method that calls callNextMethod()", g(grandchild))
S4_generic(new_generic("h", "x"))
method(h, getClass("Parent")) <- function(x, ...) "S7 method for Parent"
method(h, getClass("Child")) <- function(x, ...) {
  paste("S7 method for Child, then", callNextMethod())
}
try_("h(child): S7 method that calls callNextMethod()", h(child))

cat("\n## Multiple dispatch\n")
S4_generic(new_generic("m", c("x", "y")))
method(m, list(getClass("Child"), getClass("Parent"))) <- function(x, y, ...) {
  "S7 method for Child, Parent"
}
method(m, list(getClass("Parent"), getClass("Child"))) <- function(x, y, ...) {
  "S7 method for Parent, Child"
}
try_("m(child, child), S7 says", s7_says(m, child, child))
try_("m(child, child)", m(child, child))
S4_generic(new_generic("n", c("x", "y")))
method(n, list(getClass("Child"), class_any)) <- function(x, y, ...) {
  "S7 method for Child, ANY"
}
method(n, list(getClass("Parent"), getClass("GrandChild"))) <- function(
  x,
  y,
  ...
) {
  "S7 method for Parent, GrandChild"
}
try_("n(child, grandchild), S7 says", s7_says(n, child, grandchild))
try_("n(child, grandchild)", n(child, grandchild))
cat("  method_explain(n, object = list(child, grandchild)):\n")
out <- capture.output(method_explain(n, object = list(child, grandchild)))
cat(paste0("    ", out[nzchar(out)]), sep = "\n")
