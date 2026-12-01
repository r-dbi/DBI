# A backend's objects under a changed DBI, with whichever backend and DBI come first on the library path.
# Creates a driver and a connection, shows their slots or S7 properties, validity, a query,
# and the new superclass where DBI has one.
# With `save <file>`, saves the driver and the connection with saveRDS(); with `read <file>`,
# reads them back and shows what still works.
# Run as: R_LIBS=... Rscript e4-probe.R <RSQLite|probes7> [save|read <file>]
args <- commandArgs(TRUE)
pkg <- args[[1]]
mode <- if (length(args) > 1) args[[2]] else "none"
file <- if (length(args) > 2) args[[3]]
suppressPackageStartupMessages(library(DBI))
cat(
  "DBI",
  format(packageVersion("DBI")),
  ";",
  pkg,
  "from",
  basename(dirname(find.package(pkg))),
  "\n"
)
step <- function(label, expr) {
  res <- tryCatch(
    paste(format(expr), collapse = " "),
    error = function(e) paste("error:", sub("\n.*", "", conditionMessage(e)))
  )
  cat("  ", label, ": ", res, "\n", sep = "")
}
fields <- function(x) {
  if (inherits(x, "S7_object") && !isS4(x)) {
    nms <- S7::prop_names(x)
    vals <- lapply(nms, function(n) S7::prop(x, n))
  } else {
    nms <- methods::slotNames(x)
    vals <- lapply(nms, function(n) methods::slot(x, n))
  }
  short <- vapply(
    vals,
    function(v) {
      if (is.atomic(v) && length(v) == 1) format(v) else class(v)[[1]]
    },
    ""
  )
  paste0(nms, "=", short, collapse = " ")
}
valid <- function(x) {
  if (inherits(x, "S7_object") && !isS4(x)) {
    S7::validate(x)
    TRUE
  } else {
    methods::validObject(x, test = TRUE)
  }
}
make_driver <- function() {
  if (pkg == "RSQLite") RSQLite::SQLite() else probes7::ProbeS7()
}
query <- function(con) dbGetQuery(con, "SELECT 1 AS a")$a

drv <- make_driver()
con <- dbConnect(drv, ":memory:")
cat("New objects\n")
step("driver fields", fields(drv))
step("connection fields", fields(con))
step("validity of the connection", valid(con))
step("dbGetQuery()", query(con))
if (exists("dbIsClosable", asNamespace("DBI"))) {
  step("is(con, \"DBIClosable\")", methods::is(con, "DBIClosable"))
  step("dbIsClosable(con)", DBI::dbIsClosable(con))
}
if (mode == "save") {
  saveRDS(list(drv = drv, con = con), file)
  cat("Saved to", basename(file), "\n")
}
if (mode == "read") {
  old <- readRDS(file)
  cat("Objects read from", basename(file), "\n")
  step("driver fields", fields(old$drv))
  step("validity of the driver", valid(old$drv))
  step(
    "dbConnect() with the driver read back, then dbGetQuery()",
    query(dbConnect(old$drv, ":memory:"))
  )
  step("connection fields", fields(old$con))
  step("validity of the connection", valid(old$con))
  step("dbIsValid() on the connection read back", dbIsValid(old$con))
}
