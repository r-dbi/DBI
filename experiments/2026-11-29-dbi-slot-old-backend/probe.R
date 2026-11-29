# What works and what fails with the `.dbi` slot for the connections and results of each backend,
# with whatever DBI and backends the library holds.
# Usage: Rscript probe.R <dir with the files of save-objects.R>
source(file.path(
  dirname(sub(
    "^--file=",
    "",
    grep("^--file=", commandArgs(FALSE), value = TRUE)
  )),
  "helpers.R"
))
dir <- commandArgs(TRUE)[[1]]

suppressPackageStartupMessages(library(methods))
p(library(DBI))
show_dbi()

backends <- list(
  minibackend = list(
    drv = quote(minibackend::mini()),
    connect = quote(dbConnect(drv)),
    conn_class = "MiniConnection",
    res_class = "MiniResult",
    new_conn = quote(new("MiniConnection", name = "direct", state = new.env())),
    query = "SELECT 1"
  ),
  RSQLite = list(
    drv = quote(RSQLite::SQLite()),
    connect = quote(dbConnect(drv, ":memory:")),
    conn_class = "SQLiteConnection",
    res_class = "SQLiteResult",
    new_conn = quote(new("SQLiteConnection", dbname = "direct")),
    query = "SELECT 1 AS x"
  )
)

for (pkg in names(backends)) {
  rm(
    list = intersect(
      ls(globalenv()),
      c(
        "drv",
        "con",
        "direct",
        "after",
        "res",
        "old_con",
        "old_con_res",
        "old_res"
      )
    ),
    envir = globalenv()
  )
  b <- backends[[pkg]]
  cc <- b$conn_class
  rc <- b$res_class

  section(paste0(pkg, ": loading"))
  p_lang(bquote(loadNamespace(.(pkg))))
  p_lang(bquote(packageVersion(.(pkg))))

  section(paste0(pkg, ": class definitions"))
  p_lang(bquote(slotNames(.(cc))))
  p_lang(bquote(names(getClass(.(cc))@slots)))
  p_lang(bquote(getClass(.(cc))@package))
  p_lang(bquote(identical(
    getClass(.(cc)),
    get(.(paste0(".__C__", cc)), envir = asNamespace(.(pkg)))
  )))
  p_lang(bquote(grep(
    "^[.]__C__",
    ls(asNamespace(.(pkg)), all.names = TRUE),
    value = TRUE
  )))
  p(names(getClass("DBIConnection")@slots))
  p_lang(bquote(names(getClass(.(cc))@contains)))
  p_lang(bquote(isVirtualClass(.(cc))))
  p_lang(bquote(isVirtualClass("DBIConnection")))
  p_lang(bquote(slotNames(.(rc))))

  section(paste0(pkg, ": connection from dbConnect()"))
  p_lang(bquote(class(drv <- .(b$drv))))
  p_lang(bquote(class(con <- .(b$connect))))
  p(names(attributes(con)))
  p(lapply(attr(con, ".dbi", exact = TRUE), class))
  p(lapply(con@.dbi, class))
  p(lapply(slot(con, ".dbi"), class))
  p(identical(con@.dbi, list()))
  p(validObject(con))
  p(validObject(con, complete = TRUE))
  p(is(con, "DBIConnection"))
  p(inherits(con, "DBIConnection"))
  p(isVirtualClass(class(con)))
  p(str(con, give.attr = FALSE))

  section(paste0(pkg, ": connection from new()"))
  p_lang(bquote(class(direct <- .(b$new_conn))))
  p(names(attributes(direct)))
  p(attr(direct, ".dbi", exact = TRUE))
  p(direct@.dbi)
  p(slot(direct, ".dbi"))
  p(validObject(direct, complete = TRUE))
  p(is(direct, "DBIConnection"))
  p({
    after <- direct
    after@.dbi <- list()
    identical(after, direct)
  })
  p({
    after <- direct
    attr(after, ".dbi") <- list()
    identical(after, direct)
  })
  p(validObject(after, complete = TRUE))
  p(after@.dbi)

  section(paste0(pkg, ": result"))
  p_lang(bquote(class(res <- dbSendQuery(con, .(b$query)))))
  p(names(attributes(res)))
  p(names(attr(res, ".dbi", exact = TRUE)))
  p(identical(attr(res, ".dbi", exact = TRUE)$conn, con))
  p(names(res@.dbi))
  p(identical(res@.dbi, list()))
  p(validObject(res, complete = TRUE))
  p(dbFetch(res))
  p(dbClearResult(res))
  p(dbDisconnect(con))

  section(paste0(pkg, ": objects saved with saveRDS() under the old DBI"))
  p_lang(bquote(class(
    old_con <- readRDS(file.path(dir, .(paste0(pkg, "-con.rds"))))
  )))
  p(names(attributes(old_con)))
  p(attr(old_con, ".dbi", exact = TRUE))
  p(old_con@.dbi)
  p(validObject(old_con, complete = TRUE))
  p_lang(bquote(class(old_con_res <- dbSendQuery(old_con, .(b$query)))))
  p(names(attr(old_con_res, ".dbi", exact = TRUE)))
  p(names(old_con_res@.dbi))
  p(dbFetch(old_con_res))
  p_lang(bquote(class(
    old_res <- readRDS(file.path(dir, .(paste0(pkg, "-res.rds"))))
  )))
  p(names(attributes(old_res)))
  p(old_res@.dbi)
  p(dbFetch(old_res))
}

section("minicopy: a package that does not import DBI's class metadata")
p(names(getClass("DBIConnection")@slots))
p(names(get(".__C__DBIConnection", envir = asNamespace("DBI"))@slots))
p(loadNamespace("minicopy"))
p(grep(
  "^[.]__C__",
  ls(asNamespace("minicopy"), all.names = TRUE),
  value = TRUE
))
p(names(get(".__C__DBIConnection", envir = asNamespace("minicopy"))@slots))
p(names(getClass("DBIConnection")@slots))
p(slotNames("DBIConnection"))
p(names(get(".__C__DBIConnection", envir = asNamespace("DBI"))@slots))
p(slotNames("CopyConnection"))
p(names(attributes(new("CopyConnection", name = "copy"))))
p(slotNames("MiniConnection"))
p(names(attributes(new("MiniConnection", name = "direct", state = new.env()))))
p(is(new("CopyConnection", name = "copy"), "DBIConnection"))
p(setClass(
  "LaterConnection",
  contains = "DBIConnection",
  slots = c(name = "character"),
  where = globalenv()
))
p(slotNames("LaterConnection"))
p(names(attributes(new("LaterConnection", name = "later"))))
