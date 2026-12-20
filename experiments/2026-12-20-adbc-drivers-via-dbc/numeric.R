# How a bare decimal literal such as `1.5`, which DBItest uses throughout,
# arrives in R from PostgreSQL,
# with the driver from dbc and with adbcpostgresql.
# Usage: Rscript numeric.R
# Reads the URI from ADBI_TEST_POSTGRESQL_URI.
source(file.path(
  dirname(sub(
    "^--file=",
    "",
    grep("^--file=", commandArgs(FALSE), value = TRUE)
  )),
  "helpers.R"
))

suppressPackageStartupMessages(library(DBI))

probe <- function(driver) {
  p_lang(bquote(
    con <- dbConnect(.(driver), uri = Sys.getenv("ADBI_TEST_POSTGRESQL_URI"))
  ))
  p(dbGetQuery(con, "SELECT pg_typeof(1.5)::text AS type"))
  p(str(dbGetQuery(
    con,
    "SELECT 1.5 AS bare, 1.5::numeric(10, 2) AS typmod, 1.5::float8 AS float8"
  )))
  p(dbGetQueryArrow(
    con,
    "SELECT 1.5 AS bare, 1.5::float8 AS float8"
  )$get_schema())
  p(dbDisconnect(con))
}

section("postgresql (dbc)")
probe(quote(adbi::adbi("postgresql")))

section("adbcpostgresql")
probe(quote(adbi::adbi(pkg = "adbcpostgresql")))
