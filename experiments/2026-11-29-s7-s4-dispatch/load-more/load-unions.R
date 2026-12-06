# Class unions and a registered S3 class from probeunion (defined at load time)
# or probeuniontop (defined at top level), with whichever DBI comes first on the library path.
# Run as: R_LIBS=... Rscript load-unions.R probeunion|probeuniontop
suppressPackageStartupMessages(library(DBI))
pkg <- commandArgs(TRUE)[[1]]
try_ <- function(label, expr) {
  res <- tryCatch(
    paste(format(expr), collapse = " "),
    error = function(e) {
      paste("error:", strtrim(gsub("\n", " ", conditionMessage(e)), 110))
    }
  )
  cat("  ", label, ": ", res, "\n", sep = "")
}
cat(
  "DBI from",
  basename(dirname(find.package("DBI"))),
  ";",
  pkg,
  "installed against",
  basename(dirname(find.package(pkg))),
  "\n"
)
db <- new.env()
invisible(lazyLoad(file.path(find.package(pkg), "R", pkg), envir = db))
try_("frozen at installation (.__C__ and .__T__)", {
  x <- grep("^\\.__[CT]__", names(db), value = TRUE)
  if (length(x)) sort(x) else "none"
})
invisible(loadNamespace(pkg))
table <- get(".classTable", envir = asNamespace("methods"))
try_(
  "superclasses of DBIConnection in DBI's namespace",
  names(get(".__C__DBIConnection", asNamespace("DBI"))@contains)
)
try_(
  "superclasses of DBIConnection in the class cache",
  names(getClass("DBIConnection")@contains)
)
ns <- asNamespace(pkg)
conn <- ns$new_conn()
try_(
  "slots of ProbeUConnection",
  sort(names(getClass("ProbeUConnection")@slots))
)
try_("prototype: new_conn()@flag", conn@flag)
try_("validity: validObject(new('ProbeUConnection', flag = c(TRUE, FALSE)))", {
  validObject(new("ProbeUConnection", flag = c(TRUE, FALSE)))
  "valid"
})
try_("probe_kind(<ProbeUConnection>)", ns$probe_kind(conn))
try_("probe_kind(NULL)", ns$probe_kind(NULL))
try_("probe_kind(<probe_s3>)", ns$probe_kind(ns$new_s3()))
try_("dbIsValid(<probe_s3>), whose method returns TRUE", dbIsValid(ns$new_s3()))
rsqlite <- dbConnect(RSQLite::SQLite())
try_("probe_kind(<SQLiteConnection>)", ns$probe_kind(rsqlite))
try_(
  "is(<SQLiteConnection>, 'ProbeDBIConnOrResult')",
  is(rsqlite, "ProbeDBIConnOrResult")
)
res <- dbSendQuery(rsqlite, "SELECT 1")
try_("probe_kind(<SQLiteResult>)", ns$probe_kind(res))
dbClearResult(res)
dbDisconnect(rsqlite)
