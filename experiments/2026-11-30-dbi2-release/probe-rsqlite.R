# Connects to RSQLite with whichever RSQLite and DBI come first on the library path,
# and shows the connection class as the session sees it.
# Run as: R_LIBS=... Rscript probe-rsqlite.R
suppressPackageStartupMessages(library(DBI))
cat(
  "DBI",
  format(packageVersion("DBI")),
  "from",
  basename(dirname(find.package("DBI"))),
  "; RSQLite from",
  basename(dirname(find.package("RSQLite"))),
  "\n"
)
res <- tryCatch(
  {
    con <- dbConnect(RSQLite::SQLite(), ":memory:")
    cat("connected; dbGetQuery():", dbGetQuery(con, "SELECT 1 AS a")$a, "\n")
    def <- getClass("SQLiteConnection")
    cat("slots of SQLiteConnection:", names(def@slots), "\n")
    cat("superclasses:", names(def@contains), "\n")
    cat("validObject():", isTRUE(validObject(con, test = TRUE)), "\n")
    dbDisconnect(con)
  },
  error = function(e) {
    cat("Error of class", paste(class(e), collapse = ", "), "\n")
    cat(conditionMessage(e), "\n")
  }
)
