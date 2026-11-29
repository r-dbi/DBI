# S7 tools on the connections of several backends, loaded in one session with the DBI variant s7v:
# the RSQLite and duckdb binaries from the default library, built against DBI 1.3.0,
# the S4 probe backend `probebackend` installed against whichever variant comes first on the library path,
# and the S7 probe backend `probes7` installed against s7v.
# Run as: R_LIBS=$WORK/lib/probe-<x>:$WORK/lib/probes7-s7v:$WORK/lib/s7v:$WORK/lib/S7 Rscript s7-tools.R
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
cat("; S7", format(packageVersion("S7")), "\n")
cat(
  "probebackend installed against DBI from",
  basename(dirname(find.package("probebackend"))),
  "\n"
)

# A generic of another package, with an S7 method for DBI's S7 class DBIConnection
describe <- new_generic("describe", "x")
method(describe, DBI::DBIConnection) <- function(x) {
  "S7 method for DBIConnection"
}

cons <- list(
  RSQLite = DBI::dbConnect(RSQLite::SQLite()),
  duckdb = DBI::dbConnect(duckdb::duckdb()),
  probebackend = DBI::dbConnect(probebackend::Probe()),
  probes7 = DBI::dbConnect(probes7::ProbeS7())
)

for (name in names(cons)) {
  con <- cons[[name]]
  cat("\n##", name, "\n")
  try_("class", class(con)[[1]])
  try_("dbGetQuery()", DBI::dbGetQuery(con, "SELECT 1 AS a")[[1]])
  try_("is(con, 'DBIConnection')", is(con, "DBIConnection"))
  try_("S7_inherits(con, DBIConnection)", S7_inherits(con, DBI::DBIConnection))
  try_("S7_inherits(con)", S7_inherits(con))
  try_("describe(con)", describe(con))
  try_("prop(con, '.dbi')", deparse(prop(con, ".dbi")))
  try_("con@.dbi", deparse(con@.dbi))
  try_(
    "S7 method found for dbGetQuery()",
    vapply(
      method(DBI::dbGetQuery, object = list(con, "SELECT 1"))@signature,
      S7:::class_desc,
      character(1)
    )
  )
  try_(
    "S4 method selected for dbGetQuery()",
    selectMethod(
      DBI::dbGetQuery,
      signature(class(con)[[1]], "character")
    )@defined[[1]]
  )
  try_("dbDisconnect()", DBI::dbDisconnect(con))
}

cat("\n## S4 code that refers to DBI's methods for dbGetQuery()\n")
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
  "callNextMethod() from an S4 method (an error here is expected)",
  DBI::dbGetQuery(local, "SELECT 1")
)
try_(
  "getMethod('dbGetQuery', c('DBIConnection', 'character'))",
  class(getMethod("dbGetQuery", c("DBIConnection", "character")))
)
try_(
  "existsMethod('dbGetQuery', c('DBIConnection', 'character'))",
  existsMethod("dbGetQuery", c("DBIConnection", "character"))
)
try_(
  "method(dbGetQuery, list(DBIConnection, class_character))",
  class(method(DBI::dbGetQuery, list(DBI::DBIConnection, class_character)))[[1]]
)
