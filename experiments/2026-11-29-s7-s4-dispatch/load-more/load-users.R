# probeuser: a subclass of probeload's connection class defined at top level and one defined at load time,
# with whichever DBI comes first on the library path.
suppressPackageStartupMessages(library(DBI))
try_ <- function(label, expr) {
  res <- tryCatch(
    paste(format(expr), collapse = " "),
    error = function(e) {
      paste("error:", strtrim(gsub("\n", " ", conditionMessage(e)), 110))
    }
  )
  cat("  ", label, ": ", res, "\n", sep = "")
}
lib <- function(p) basename(dirname(find.package(p)))
cat(
  "DBI from",
  lib("DBI"),
  "; probeuser from",
  lib("probeuser"),
  "; probeload from",
  lib("probeload"),
  "\n"
)
db <- new.env()
invisible(lazyLoad(
  file.path(find.package("probeuser"), "R", "probeuser"),
  envir = db
))
try_(
  "frozen at installation (.__C__ and .__T__)",
  sort(grep("^\\.__[CT]__", names(db), value = TRUE))
)
try_("loadNamespace('probeuser'), which loads probeload", {
  loadNamespace("probeuser")
  "ok"
})
try_(
  "slots of DBIConnection in the class cache after loading probeuser",
  sort(names(getClass("DBIConnection")@slots))
)
try_(
  "the cached DBIConnection is DBI's own",
  identical(
    getClass("DBIConnection"),
    get(".__C__DBIConnection", asNamespace("DBI"))
  )
)
ns <- asNamespace("probeuser")
for (f in c("new_top", "new_load")) {
  try_(paste0(f, "(): attributes"), sort(names(attributes(ns[[f]]()))))
  try_(paste0(f, "(): validObject()"), {
    validObject(ns[[f]]())
    "valid"
  })
  try_(paste0(f, "(): dbGetQuery()"), dbGetQuery(ns[[f]](), "SELECT 1")[[1]])
}
