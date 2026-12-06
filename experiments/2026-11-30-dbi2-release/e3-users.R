# Packages that are no backends but use DBI's classes: sf, pool and dbplyr, with RSQLite,
# with whichever RSQLite and DBI come first on the library path.
# Run as: R_LIBS=... Rscript e3-users.R
suppressPackageStartupMessages(library(DBI))
cat(
  "DBI",
  format(packageVersion("DBI")),
  "; RSQLite from",
  basename(dirname(find.package("RSQLite"))),
  "\n"
)
con <- dbConnect(RSQLite::SQLite(), ":memory:")
cat("slots of the connection:", methods::slotNames(con), "\n")
step <- function(label, expr) {
  res <- tryCatch(
    paste(format(expr), collapse = " "),
    error = function(e) paste("error:", sub("\n.*", "", conditionMessage(e)))
  )
  cat(label, ": ", res, "\n", sep = "")
}
invisible(suppressPackageStartupMessages(loadNamespace("sf")))
step(
  "sf: method selected for dbWriteTable(<SQLiteConnection>, <character>, <sf>)",
  paste(
    methods::selectMethod(
      "dbWriteTable",
      c("SQLiteConnection", "character", "sf")
    )@defined,
    collapse = ","
  )
)
step("sf: st_write() and st_read() through the connection", {
  x <- sf::st_sf(
    a = 1:2,
    geometry = sf::st_sfc(sf::st_point(c(0, 0)), sf::st_point(c(1, 1)))
  )
  sf::st_write(x, con, "pts", quiet = TRUE)
  nrow(dbReadTable(con, "pts"))
})
step("pool: dbGetQuery() through a pool", {
  p <- pool::dbPool(RSQLite::SQLite(), dbname = ":memory:")
  on.exit(pool::poolClose(p))
  dbGetQuery(p, "SELECT 1 AS a")$a
})
step("dbplyr: collect() of a lazy table", {
  dbWriteTable(con, "t", data.frame(a = 1:3))
  nrow(dplyr::collect(dplyr::filter(dplyr::tbl(con, "t"), a > 1)))
})
step(
  "DBI's backend check",
  if (exists("check_backends", asNamespace("DBI"))) {
    DBI:::check_backends()
    "passes"
  } else {
    "none"
  }
)
