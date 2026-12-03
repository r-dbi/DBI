# Dispatch and connection costs on RSQLite, with whichever RSQLite and DBI come first on the library path.
# Run as: R_LIBS=... Rscript bench-rsqlite.R
suppressPackageStartupMessages(library(DBI))
cat(
  "DBI",
  format(packageVersion("DBI")),
  "; RSQLite from",
  basename(dirname(find.package("RSQLite"))),
  "\n"
)
drv <- RSQLite::SQLite()
con <- dbConnect(drv, ":memory:")
dbWriteTable(con, "t", data.frame(a = 1:10, b = letters[1:10]))
print(
  bench::mark(
    dbIsValid = dbIsValid(con),
    dbGetQuery = dbGetQuery(con, "SELECT * FROM t"),
    `dbConnect + dbDisconnect` = dbDisconnect(dbConnect(drv, ":memory:")),
    min_iterations = 5000,
    check = FALSE
  )[, c("expression", "min", "median")]
)
