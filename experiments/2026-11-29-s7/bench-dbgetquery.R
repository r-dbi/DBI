# Question 4: cost of S7 base classes for a query round trip.
# Times DBI::dbGetQuery() on an in-memory RSQLite database
# with whichever DBI and RSQLite come first on the library path.
# Run as: R_LIBS=$WORK/lib/rsqlite-<variant>:$WORK/lib/<variant> Rscript bench-dbgetquery.R <label>
label <- commandArgs(TRUE)[[1]]
con <- DBI::dbConnect(RSQLite::SQLite(), ":memory:")
DBI::dbWriteTable(con, "t", data.frame(a = 1:10))
b <- bench::mark(
  dbGetQuery = DBI::dbGetQuery(con, "SELECT a FROM t"),
  dbConnect_dbDisconnect = DBI::dbDisconnect(DBI::dbConnect(
    RSQLite::SQLite(),
    ":memory:"
  )),
  min_iterations = 5000,
  check = FALSE,
  filter_gc = TRUE
)
cat(sprintf(
  "%s: DBI %s from %s, RSQLite %s from %s, attribute _S7_class on connection: %s\n",
  label,
  packageVersion("DBI"),
  basename(dirname(find.package("DBI"))),
  packageVersion("RSQLite"),
  basename(dirname(find.package("RSQLite"))),
  !is.null(attr(con, "_S7_class"))
))
print(b[, c("expression", "min", "median", "itr/sec", "n_itr")])
DBI::dbDisconnect(con)
