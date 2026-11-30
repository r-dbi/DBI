# S4 tools on DBI's generics, and DBI's classes as the RSQLite and duckdb binaries see them,
# with whichever DBI and S7 come first on the library path.
# Run as: R_LIBS=$WORK/lib/<variant>:$WORK/lib/<S7 library>:<backends> Rscript probe-dbi.R
library(S7)
# Attached, because callNextMethod() fails with "object '.SigLength' not found"
# when the generic's package is not attached, with S4 DBI too
library(DBI)
try_ <- function(label, expr) {
  res <- tryCatch(
    paste(format(expr), collapse = " "),
    error = function(e) {
      paste(
        "error:",
        strtrim(gsub("0x[0-9a-f]+", "0x...", conditionMessage(e)), 90)
      )
    }
  )
  cat("  ", label, ": ", res, "\n", sep = "")
}
cat(
  "DBI",
  format(packageVersion("DBI")),
  "from",
  basename(dirname(find.package("DBI")))
)
cat(
  "; S7",
  format(packageVersion("S7")),
  "from",
  basename(dirname(find.package("S7"))),
  "\n"
)

cat("\n## S4 tools on DBI's method for dbGetQuery()\n")
try_(
  "existsMethod('dbGetQuery', c('DBIConnection', 'character'))",
  existsMethod("dbGetQuery", c("DBIConnection", "character"))
)
try_(
  "class(getMethod('dbGetQuery', c('DBIConnection', 'character')))",
  class(getMethod("dbGetQuery", c("DBIConnection", "character")))
)
try_(
  "existsMethod('dbConnect', 'DBIConnector')",
  existsMethod("dbConnect", "DBIConnector")
)
cat("  showMethods('dbGetQuery'), without inherited methods:\n")
methods <- capture.output(showMethods("dbGetQuery", inherited = FALSE))
cat(paste0("    ", methods[nzchar(methods)]), sep = "\n")

cat("\n## S4 code that calls DBI's method for dbGetQuery()\n")
setClass("LocalConnection", contains = "DBIConnection")
setMethod(
  DBI::dbGetQuery,
  signature("LocalConnection", "character"),
  function(conn, statement, ...) {
    paste("LocalConnection method, then", callNextMethod())
  }
)
setMethod(
  DBI::dbSendQuery,
  signature("LocalConnection", "character"),
  function(conn, statement, ...) stop("DBI's method called dbSendQuery()")
)
local <- new("LocalConnection")
try_(
  "callNextMethod() from an S4 method (an error from dbSendQuery() means it reached DBI's method)",
  DBI::dbGetQuery(local, "SELECT 1")
)
try_(
  "getMethod('dbGetQuery', c('DBIConnection', 'character'))(local, 'SELECT 1')",
  getMethod("dbGetQuery", c("DBIConnection", "character"))(local, "SELECT 1")
)
try_("slots of a LocalConnection", names(getClass("LocalConnection")@slots))
try_("prop(local, '.dbi') <- list(a = 1)", {
  prop(local, ".dbi") <- list(a = 1)
  deparse(prop(local, ".dbi"))
})
try_("local@.dbi <- list(a = 1)", {
  local@.dbi <- list(a = 1)
  deparse(local@.dbi)
})
try_(
  "selectMethod('dbGetQuery', c('LocalConnection', 'character'))@defined",
  selectMethod("dbGetQuery", c("LocalConnection", "character"))@defined[[1]]
)

for (backend in c("RSQLite", "duckdb")) {
  cat("\n##", backend, "\n")
  con <- switch(
    backend,
    RSQLite = DBI::dbConnect(RSQLite::SQLite()),
    duckdb = DBI::dbConnect(duckdb::duckdb())
  )
  cl <- class(con)[[1]]
  ns <- asNamespace(backend)
  try_("class", cl)
  try_("dbGetQuery()", DBI::dbGetQuery(con, "SELECT 1 AS a")[[1]])
  try_(
    "S4 method selected for dbGetQuery()",
    selectMethod(DBI::dbGetQuery, signature(cl, "character"))@defined[[1]]
  )
  try_(
    "S7 method found for dbGetQuery()",
    vapply(
      method(DBI::dbGetQuery, object = list(con, "SELECT 1"))@signature,
      S7:::class_desc,
      character(1)
    )
  )
  try_(
    "slots, namespace copy of the class",
    names(get(paste0(".__C__", cl), ns)@slots)
  )
  try_("slots, getClass()", names(getClass(cl)@slots))
  try_("superclasses, getClass()", names(getClass(cl)@contains))
  try_("attributes of the connection", names(attributes(con)))
  try_("is(con, 'DBIConnection')", is(con, "DBIConnection"))
  try_("S7_inherits(con, DBIConnection)", S7_inherits(con, DBI::DBIConnection))
  try_("validObject(con)", {
    validObject(con)
    "valid"
  })
  try_("con@.dbi", deparse(con@.dbi))
  try_("prop(con, '.dbi')", deparse(prop(con, ".dbi")))
  try_("prop(con, '.dbi') <- list(a = 1)", {
    prop(con, ".dbi") <- list(a = 1)
    deparse(prop(con, ".dbi"))
  })
  try_("con@.dbi <- list(a = 1)", {
    con@.dbi <- list(a = 1)
    deparse(con@.dbi)
  })
  try_(
    "dbGetQuery() after con@.dbi <-",
    DBI::dbGetQuery(con, "SELECT 1 AS a")[[1]]
  )
  try_("dbDisconnect()", DBI::dbDisconnect(con))
}

cat("\n## Unregistering DBI's S7 method for dbGetQuery() in the session\n")
if (
  inherits(
    get0("DBIConnection", asNamespace("DBI"), inherits = FALSE),
    "S7_class"
  )
) {
  try_("method(dbGetQuery, list(DBIConnection, class_character)) <- NULL", {
    method(dbGetQuery, list(DBI::DBIConnection, class_character)) <- NULL
    "done"
  })
  try_(
    "existsMethod('dbGetQuery', c('DBIConnection', 'character')) afterwards",
    existsMethod("dbGetQuery", c("DBIConnection", "character"))
  )
}
