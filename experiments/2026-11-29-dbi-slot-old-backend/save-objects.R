# Saves a result, then the connection with the result cleared, of each backend with saveRDS(),
# to read them back with another DBI.
# Usage: Rscript save-objects.R <dir>
source(file.path(
  dirname(sub(
    "^--file=",
    "",
    grep("^--file=", commandArgs(FALSE), value = TRUE)
  )),
  "helpers.R"
))
dir <- commandArgs(TRUE)[[1]]

library(DBI)
show_dbi()

section("minibackend")
p(class(con <- dbConnect(minibackend::mini())))
p(names(attributes(con)))
p(class(res <- dbSendQuery(con, "SELECT 1")))
p(names(attributes(res)))
saveRDS(res, file.path(dir, "minibackend-res.rds"))
p(dbClearResult(res))
saveRDS(con, file.path(dir, "minibackend-con.rds"))

section("RSQLite")
p(class(con <- dbConnect(RSQLite::SQLite(), ":memory:")))
p(names(attributes(con)))
p(class(res <- dbSendQuery(con, "SELECT 1 AS x")))
p(names(attributes(res)))
saveRDS(res, file.path(dir, "RSQLite-res.rds"))
p(dbClearResult(res))
saveRDS(con, file.path(dir, "RSQLite-con.rds"))
