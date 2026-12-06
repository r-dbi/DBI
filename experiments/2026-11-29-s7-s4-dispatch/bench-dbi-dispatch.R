# Cost of DBI's dbGetQuery() without a database: an S4 connection class that extends DBIConnection
# and has cheap methods for dbSendQuery(), dbFetch() and dbClearResult(),
# so that the time is mostly dispatch, with whichever DBI and S7 come first on the library path.
# Run as: R_LIBS=$WORK/lib/<variant>:$WORK/lib/<S7 library> Rscript bench-dbi-dispatch.R
library(DBI)
cat(
  "DBI from",
  basename(dirname(find.package("DBI"))),
  "; S7 from",
  basename(dirname(find.package("S7"))),
  "\n"
)
setClass("BenchConnection", contains = "DBIConnection")
setClass("BenchResult", contains = "DBIResult")
res <- new("BenchResult")
df <- data.frame(a = 1)
setMethod(
  "dbSendQuery",
  c("BenchConnection", "character"),
  function(conn, statement, ...) res
)
setMethod("dbFetch", "BenchResult", function(res, n = -1, ...) df)
setMethod("dbClearResult", "BenchResult", function(res, ...) TRUE)
con <- new("BenchConnection")
stopifnot(identical(dbGetQuery(con, "SELECT 1"), df))
print(
  bench::mark(
    `dbGetQuery(), DBI's method for DBIConnection` = dbGetQuery(
      con,
      "SELECT 1"
    ),
    `dbSendQuery(), the backend's S4 method` = dbSendQuery(con, "SELECT 1"),
    min_iterations = 20000,
    check = FALSE
  )[, c("expression", "min", "median")]
)
