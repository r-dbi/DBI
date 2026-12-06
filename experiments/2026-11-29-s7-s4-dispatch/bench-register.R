# Cost of S4_register() with many generics made with S4_generic(),
# and of `method<-` for an S4 class on such a generic,
# with whichever S7 comes first on the library path.
# Matrix and stats4 add their S4 generics to the methods package's cache, which S7m scans.
# Run as: R_LIBS=$WORK/lib/<S7 library> Rscript bench-register.R
library(S7)
suppressPackageStartupMessages({
  library(Matrix)
  library(stats4)
})
cat("S7 from", basename(dirname(find.package("S7"))), "\n")
cat(
  "S4 generics cached:",
  length(names(get(".genericTable", asNamespace("methods")))),
  "\n"
)
for (i in 1:20) {
  g <- new_generic(paste0("lg", i), "x")
  assign(paste0("lg", i), g)
  S4_generic(g)
  for (j in 1:20) {
    cl <- new_class(paste0("C", i, "_", j))
    S4_register(cl)
    method(g, cl) <- function(x, ...) 1
  }
}
for (round in 1:3) {
  t <- system.time(
    for (k in 1:50) {
      S4_register(new_class(paste0("New", round, "_", k)))
    }
  )[["elapsed"]]
  cat(
    "round",
    round,
    ": S4_register() of a new class, 20 linked generics with 20 methods each:",
    round(t / 50 * 1000, 1),
    "ms per class\n"
  )
}
setClass("Q", representation("VIRTUAL"))
for (round in 1:3) {
  t <- system.time(
    for (i in 1:200) {
      suppressMessages(method(lg1, getClass("Q")) <- function(x, ...) i)
    }
  )[["elapsed"]]
  cat(
    "round",
    round,
    ": method<- for an S4 class on a linked generic:",
    round(t / 200 * 1000, 2),
    "ms per call\n"
  )
}
