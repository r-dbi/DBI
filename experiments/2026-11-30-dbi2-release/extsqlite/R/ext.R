# A subclass of RSQLite's connection class, defined at top level and so frozen at installation,
# as rangeMapper, Andromeda, basedosdados and RGreenplum do with the classes of RSQLite, duckdb, bigrquery and RPostgres.
setClass("ExtConnection", contains = "SQLiteConnection")

ext_connect <- function() {
  new("ExtConnection", DBI::dbConnect(RSQLite::SQLite(), ":memory:"))
}
