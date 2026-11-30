# The odbc binary with SQLite through ODBC, with whichever DBI comes first on the library path.
# Run as: R_LIBS=... Rscript load-odbc.R
suppressPackageStartupMessages(library(DBI))
try_ <- function(label, expr) {
  res <- tryCatch(
    paste(format(expr), collapse = " "),
    error = function(e) {
      paste(class(e)[[1]], strtrim(gsub("\n", " ", conditionMessage(e)), 130))
    }
  )
  cat("  ", label, ": ", res, "\n", sep = "")
}
d <- packageDescription("odbc")
cat(
  "DBI from",
  basename(dirname(find.package("DBI"))),
  "; odbc",
  d$Version,
  "from",
  basename(dirname(find.package("odbc"))),
  "built",
  d$Built,
  "\n"
)
try_("odbc::odbcListDrivers()$name", unique(odbc::odbcListDrivers()$name))
con <- NULL
try_("dbConnect(odbc::odbc(), driver = 'SQLite3')", {
  con <- dbConnect(odbc::odbc(), driver = "SQLite3", database = ":memory:")
  class(con)[[1]]
})
if (!is.null(con)) {
  try_("dbGetQuery()", dbGetQuery(con, "SELECT 1 AS a")[[1]])
  try_(
    "slots of the connection's class",
    sort(names(getClass(class(con))@slots))
  )
  try_("con@.dbi", deparse(con@.dbi))
  try_("validObject(con)", {
    validObject(con)
    "valid"
  })
  try_("dbQuoteIdentifier(con, SQL('x'))", dbQuoteIdentifier(con, SQL("x")))
  m <- getMethod("dbQuoteIdentifier", c("OdbcConnection", "SQL"))
  try_(
    "odbc's method for OdbcConnection and SQL, frozen from DBI at installation, is DBI's current one",
    identical(
      body(m),
      body(getMethod("dbQuoteIdentifier", c("DBIConnection", "SQL")))
    )
  )
  try_(
    "getMethod('dbGetQuery', c('DBIConnection', 'character'), asNamespace('DBI')), as odbc does for another method",
    class(getMethod(
      "dbGetQuery",
      c("DBIConnection", "character"),
      asNamespace("DBI")
    ))[[1]]
  )
  dbDisconnect(con)
}
try_("dbConnect(..., dbms.name = 'MyDBMS'): run-time setClass()", {
  con2 <- dbConnect(
    odbc::odbc(),
    driver = "SQLite3",
    database = ":memory:",
    dbms.name = "MyDBMS"
  )
  on.exit(dbDisconnect(con2))
  def <- getClass("MyDBMS")
  paste0(
    "class ",
    class(con2)[[1]],
    " of package ",
    def@package,
    "; superclasses ",
    paste(names(def@contains), collapse = " "),
    "; slots ",
    paste(sort(names(def@slots)), collapse = " "),
    "; dbGetQuery() gives ",
    dbGetQuery(con2, "SELECT 1 AS a")[[1]]
  )
})
