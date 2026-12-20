# Connects through each ADBC Driver Manager name that dbc installed,
# runs a query, writes, overwrites and reads back a table,
# and asks for the type of a blob and of a double,
# directly and through dbCreateTable().
# Then the same for two drivers that dbc installed outside the default location,
# loaded by the path of their manifest.
# Then a check of why MariaDB needs ANSI_QUOTES in sql_mode,
# and the type that RMariaDB uses for a blob.
# Usage: Rscript smoke.R
# Reads the URIs from ADBI_TEST_POSTGRESQL_URI, ADBI_TEST_MYSQL_URI
# and SMOKE_MARIADB_URI.
# Reads the manifests from SMOKE_MYSQL_OLD_MANIFEST and SMOKE_MARIADB_MANIFEST.
source(file.path(
  dirname(sub(
    "^--file=",
    "",
    grep("^--file=", commandArgs(FALSE), value = TRUE)
  )),
  "helpers.R"
))

suppressPackageStartupMessages(library(DBI))

smoke <- function(connect) {
  p_lang(bquote(con <- .(connect)))
  p(dbGetQuery(con, "SELECT 1 AS x"))
  # The name that adbi looks up the blob type and the temporary schema by
  p(adbi:::db_vendor_name(con@connection$database$driver, con@connection))
  p(dbWriteTable(con, "smoke", data.frame(a = 1:3, b = c("x", "y", "z"))))
  p(dbWriteTable(
    con,
    "smoke",
    data.frame(a = 4:5, b = c("v", "w")),
    overwrite = TRUE
  ))
  p(dbReadTable(con, "smoke"))
  p(dbDataType(con, blob::blob(as.raw(1:3))))
  p(dbCreateTable(con, "smoke_blob", data.frame(b = blob::blob(as.raw(1:3)))))
  p(dbExistsTable(con, "smoke_blob"))
  p(if (dbExistsTable(con, "smoke_blob")) dbRemoveTable(con, "smoke_blob"))
  # adbi takes every other type from DBI's ANSI() driver
  p(dbDataType(con, 1.5))
  p(dbCreateTable(con, "smoke_double", data.frame(a = 1.5)))
  p(if (dbExistsTable(con, "smoke_double")) dbRemoveTable(con, "smoke_double"))
  p(dbRemoveTable(con, "smoke"))
  p(dbDisconnect(con))
}

section("adbi")
p(packageVersion("adbi"))
p(substr(packageDescription("adbi")$RemoteSha, 1, 7))

section("sqlite")
smoke(quote(
  dbConnect(adbi::adbi("sqlite"), uri = tempfile(fileext = ".sqlite"))
))

section("duckdb")
smoke(quote(
  dbConnect(adbi::adbi("duckdb"), path = tempfile(fileext = ".duckdb"))
))

section("postgresql")
smoke(quote(
  dbConnect(
    adbi::adbi("postgresql"),
    uri = Sys.getenv("ADBI_TEST_POSTGRESQL_URI")
  )
))

section("mysql, against MariaDB")
smoke(quote(
  dbConnect(adbi::adbi("mysql"), uri = Sys.getenv("ADBI_TEST_MYSQL_URI"))
))

section("mysql at an older version, by the path of its manifest")
smoke(quote(
  dbConnect(
    adbi::adbi(Sys.getenv("SMOKE_MYSQL_OLD_MANIFEST")),
    uri = Sys.getenv("ADBI_TEST_MYSQL_URI")
  )
))

section("mariadb, by the path of its manifest")
smoke(quote(
  dbConnect(
    adbi::adbi(Sys.getenv("SMOKE_MARIADB_MANIFEST")),
    uri = Sys.getenv("SMOKE_MARIADB_URI")
  )
))

section("MariaDB without ANSI_QUOTES, with the older mysql driver")
p(
  con <- dbConnect(
    adbi::adbi(Sys.getenv("SMOKE_MYSQL_OLD_MANIFEST")),
    uri = Sys.getenv("ADBI_TEST_MYSQL_URI")
  )
)
p(dbGetQuery(con, "SELECT @@SESSION.sql_mode AS sql_mode"))
p(dbQuoteIdentifier(con, "smoke_quotes"))
p(dbExecute(con, "SET SESSION sql_mode = 'STRICT_TRANS_TABLES'"))
p(dbGetQuery(con, "SELECT @@SESSION.sql_mode AS sql_mode"))
p(dbWriteTable(con, "smoke_quotes", data.frame(a = 1L)))
p(dbExistsTable(con, "smoke_quotes"))
p(dbReadTable(con, "smoke_quotes"))
p(dbGetQuery(
  con,
  paste("SELECT * FROM", dbQuoteIdentifier(con, "smoke_quotes"))
))
p(dbCreateTable(con, "smoke_quotes_2", data.frame(a = 1L)))
p(dbRemoveTable(con, "smoke_quotes"))
p(dbExecute(con, "DROP TABLE IF EXISTS smoke_quotes"))
p(dbDisconnect(con))

section("RMariaDB's type for a blob, for comparison")
p(packageVersion("RMariaDB"))
p(dbDataType(RMariaDB::MariaDB(), blob::blob(as.raw(1:3))))
