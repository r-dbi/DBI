# Backends that define their classes and methods at top level (probebackend, probes7)
# or in .onLoad (probeload, probes7load), each installed against some DBI variant,
# loaded together with whichever DBI comes first on the library path.
# Backends that cannot load with that DBI are reported and skipped.
# Run as: R_LIBS=<backend libraries>:$WORK/lib/<variant>:$WORK/lib/S7m:... Rscript load-probe.R
suppressPackageStartupMessages(library(DBI))
try_ <- function(label, expr) {
  res <- tryCatch(
    paste(format(expr), collapse = " "),
    error = function(e) {
      paste(
        "error:",
        gsub(
          "\n",
          " ",
          strtrim(gsub("0x[0-9a-f]+", "0x...", conditionMessage(e)), 110)
        )
      )
    }
  )
  cat("  ", label, ": ", res, "\n", sep = "")
}
lib <- function(p) basename(dirname(find.package(p)))
cat("DBI from", lib("DBI"), "\n")
s7_dbi <- inherits(
  get0("DBIConnection", asNamespace("DBI"), inherits = FALSE),
  "S7_class"
)
drivers <- list(
  probebackend = function() probebackend::Probe(),
  probeload = function() probeload::Probe(),
  probes7 = function() probes7::ProbeS7(),
  probes7load = function() probes7load::ProbeS7()
)
for (name in names(drivers)) {
  cat("\n##", name, "\n")
  if (!nzchar(system.file(package = name))) {
    cat("  not on the library path\n")
    next
  }
  cat("  installed against DBI from", lib(name), "\n")
  db <- new.env()
  invisible(lazyLoad(file.path(find.package(name), "R", name), envir = db))
  try_("frozen at installation (.__C__ and .__T__ in the lazy-load database)", {
    x <- grep("^\\.__[CT]__", names(db), value = TRUE)
    if (length(x)) sort(x) else "none"
  })
  ok <- tryCatch(
    {
      loadNamespace(name)
      TRUE
    },
    error = function(e) {
      cat("  loading fails:", strtrim(conditionMessage(e), 110), "\n")
      FALSE
    }
  )
  if (!ok) {
    next
  }
  try_("S4 definition of DBIConnection in its namespace after loading", {
    d <- get0(".__C__DBIConnection", asNamespace(name), inherits = FALSE)
    if (is.null(d)) {
      "none"
    } else {
      paste0(
        "package ",
        d@package,
        ", slots ",
        paste(sort(names(d@slots)), collapse = " ")
      )
    }
  })
  con <- tryCatch(dbConnect(drivers[[name]]()), error = function(e) {
    cat(
      "  dbConnect():",
      class(e)[[1]],
      strtrim(gsub("\n", " ", conditionMessage(e)), 110),
      "\n"
    )
    NULL
  })
  if (is.null(con)) {
    next
  }
  cl <- class(con)[[1]]
  try_("class", cl)
  try_("attributes of the connection", sort(names(attributes(con))))
  try_("is(con, 'DBIConnection')", is(con, "DBIConnection"))
  if (s7_dbi) {
    try_(
      "S7_inherits(con, DBIConnection)",
      S7::S7_inherits(con, DBI::DBIConnection)
    )
  }
  try_("validObject(con)", {
    validObject(con)
    "valid"
  })
  try_(".dbi_abi", if (isS4(con)) con@.dbi_abi else S7::prop(con, ".dbi_abi"))
  try_("con@.dbi", deparse(con@.dbi))
  try_("prop(con, '.dbi')", deparse(S7::prop(con, ".dbi")))
  try_("con@.dbi <- list(a = 1)", {
    con@.dbi <- list(a = 1)
    deparse(con@.dbi)
  })
  try_("prop(con, '.dbi') <- list(b = 2)", {
    S7::prop(con, ".dbi") <- list(b = 2)
    deparse(S7::prop(con, ".dbi"))
  })
  try_("dbGetQuery()", dbGetQuery(con, "SELECT 1")[[1]])
  try_("existsMethod('dbIsValid', class)", existsMethod("dbIsValid", cl))
  try_(
    "selectMethod('dbGetQuery', c(class, 'character'))@defined",
    selectMethod("dbGetQuery", c(cl, "character"))@defined[[1]]
  )
  try_("dbDisconnect()", dbDisconnect(con))
}
