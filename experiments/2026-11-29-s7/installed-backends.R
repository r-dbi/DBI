# Loads the RSQLite and duckdb binaries from the default library,
# built against DBI 1.3.0 with S4 classes,
# with whichever DBI comes first on the library path.
# Run as: R_LIBS=$WORK/lib/<variant> Rscript installed-backends.R
try_ <- function(label, expr) {
  res <- tryCatch(
    withCallingHandlers(
      format(expr),
      warning = function(w) {
        cat(label, ": warning: ", conditionMessage(w), "\n", sep = "")
        invokeRestart("muffleWarning")
      }
    ),
    error = function(e) {
      paste(
        "error:",
        strtrim(
          gsub(
            "0x[0-9a-f]+",
            "0x...",
            strsplit(conditionMessage(e), "\n")[[1]][[1]]
          ),
          100
        )
      )
    }
  )
  cat(label, ": ", paste(res, collapse = " "), "\n", sep = "")
}

cat(
  "DBI",
  format(packageVersion("DBI")),
  "from",
  dirname(find.package("DBI")),
  "\n"
)
cat(
  "DBIConnection is an S7 class:",
  inherits(asNamespace("DBI")$DBIConnection, "S7_class"),
  "\n"
)
cat("dbConnect is an S7 generic:", inherits(DBI::dbConnect, "S7_generic"), "\n")

for (pkg in c("RSQLite", "duckdb")) {
  cat("\n##", pkg, format(packageVersion(pkg)), "\n")
  drv <- suppressMessages(
    if (pkg == "RSQLite") {
      RSQLite::SQLite()
    } else {
      duckdb::duckdb(shared_home = FALSE)
    }
  )
  con <- DBI::dbConnect(drv)
  try_("class", class(con))
  try_("is(con, 'DBIConnection')", is(con, "DBIConnection"))
  try_("inherits(con, 'DBIConnection')", inherits(con, "DBIConnection"))
  try_("is(con)", is(con))
  try_("validObject(con)", validObject(con, complete = TRUE))
  try_("isVirtualClass('DBIConnection')", isVirtualClass("DBIConnection"))
  try_("dbGetQuery()", DBI::dbGetQuery(con, "SELECT 1 AS a"))
  DBI::dbWriteTable(con, "mtcars", mtcars)
  try_("dbReadTable() rows", nrow(DBI::dbReadTable(con, "mtcars")))
  res <- DBI::dbSendQuery(con, "SELECT * FROM mtcars")
  try_("is(res, 'DBIResult')", is(res, "DBIResult"))
  try_("dbFetch() rows", nrow(DBI::dbFetch(res)))
  DBI::dbClearResult(res)
  try_(
    "show(con)",
    strtrim(
      c(
        capture.output(show(con), type = "message"),
        capture.output(show(con))
      )[[1]],
      30
    )
  )
  try_("attr(con, '.dbi')", deparse(attr(con, ".dbi", exact = TRUE)))
  try_("con@.dbi", deparse(con@.dbi))
  try_("S7::prop(con, '.dbi')", deparse(S7::prop(con, ".dbi")))
  try_(
    "S7::S7_inherits(con, DBI:::DBIConnection)",
    S7::S7_inherits(con, asNamespace("DBI")$DBIConnection)
  )
  try_("has attribute _S7_class", !is.null(attr(con, "_S7_class")))
  try_(
    "selectMethod('dbGetQuery')@defined",
    format(selectMethod(
      DBI::dbGetQuery,
      signature(class(con), "character")
    )@defined[[1]])
  )
  try_("dbDisconnect()", DBI::dbDisconnect(con))
}

cat("\n## showMethods('dbConnect')\n")
try_("showMethods(DBI::dbConnect)", capture.output(showMethods(DBI::dbConnect)))
