# What the RSQLite and duckdb binaries, built against an S4 DBI, carry from the time they were installed,
# read from their lazy-load databases without loading them,
# and what a session that loads them sees, with whichever DBI comes first on the library path.
# Run as: _R_METHODS_SHOW_CHECKSUBCLASSES=true R_LIBS=$WORK/lib/<variant>:... Rscript inspect-binaries.R
suppressPackageStartupMessages(library(methods))
cat(
  "DBI",
  format(packageVersion("DBI")),
  "from",
  basename(dirname(find.package("DBI"))),
  "\n"
)
show_class <- function(def) {
  cat(
    "  slots:",
    paste0(names(def@slots), "=", def@slots, collapse = ", "),
    "\n"
  )
  cat("  superclasses (contains):\n")
  for (s in names(def@contains)) {
    e <- def@contains[[s]]
    cat(
      "    ",
      s,
      ": distance ",
      e@distance,
      if (length(e@by)) paste0(", by ", e@by),
      ", stored in package ",
      e@package,
      "\n",
      sep = ""
    )
  }
  cat(
    "  prototype attributes:",
    paste(names(attributes(def@prototype)), collapse = ", "),
    "\n"
  )
}
tables <- function(env) {
  sort(sub("^\\.__T__", "", grep("^\\.__T__", names(env), value = TRUE)))
}

for (pkg in c("RSQLite", "duckdb")) {
  cat("\n#", pkg, format(packageVersion(pkg)), "\n")
  cat("Built:", packageDescription(pkg)$Built, "\n")
  for (field in c(
    "Repository",
    "Packaged",
    "Depends",
    "Imports",
    "LinkingTo"
  )) {
    cat(
      field,
      ": ",
      gsub("\\s+", " ", packageDescription(pkg)[[field]] %||% ""),
      "\n",
      sep = ""
    )
  }
  db <- new.env()
  lazyLoad(file.path(find.package(pkg), "R", pkg), envir = db)
  installed <- names(db)
  cat("\n## As installed, from the lazy-load database\n")
  cat(
    "Class definitions (.__C__):",
    paste(
      sort(sub("^\\.__C__", "", grep("^\\.__C__", installed, value = TRUE))),
      collapse = ", "
    ),
    "\n"
  )
  t <- tables(db)
  cat(
    "Method tables (.__T__<generic>:<package of the generic>):",
    paste(t, collapse = ", "),
    "\n"
  )
  dbi_t <- grep(":DBI$", t, value = TRUE)
  cat("Signatures in the tables for DBI's generics:\n")
  for (x in dbi_t) {
    cat(
      "  ",
      sub(":DBI$", "", x),
      ": ",
      paste(sort(names(get(paste0(".__T__", x), db))), collapse = ", "),
      "\n",
      sep = ""
    )
  }
  gens <- Filter(function(n) is(get(n, db), "genericFunction"), sort(installed))
  cat(
    "Generics:",
    if (length(gens) == 0) {
      "none"
    } else {
      paste0(
        gens,
        " (package ",
        vapply(gens, function(n) get(n, db)@package, ""),
        ")",
        collapse = ", "
      )
    },
    "\n"
  )
  conn <- grep(
    "Connection$|_connection$",
    sub("^\\.__C__", "", grep("^\\.__C__", installed, value = TRUE)),
    value = TRUE
  )
  def <- get(paste0(".__C__", conn), db)
  cat("Class definition of ", conn, ":\n", sep = "")
  show_class(def)

  cat("\n## After loading\n")
  withCallingHandlers(
    invisible(loadNamespace(pkg)),
    warning = function(w) {
      cat("warning while loading:", conditionMessage(w), "\n")
    },
    message = function(m) cat("message while loading:", conditionMessage(m))
  )
  ns <- asNamespace(pkg)
  cat(
    "Method tables added at load:",
    paste(setdiff(tables(ns), t), collapse = ", "),
    "\n"
  )
  cur <- getClass(conn)
  same <- identical(cur@slots, def@slots) &&
    identical(names(cur@contains), names(def@contains)) &&
    identical(
      lapply(cur@contains, slot, "distance"),
      lapply(def@contains, slot, "distance")
    )
  cat(
    "getClass(\"",
    conn,
    "\") has the installed slots and superclasses: ",
    same,
    "\n",
    sep = ""
  )
  cat("DBIConnection now:\n")
  show_class(getClass("DBIConnection"))
}
