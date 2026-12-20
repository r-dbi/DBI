# Summarizes the runs of dbitest.R: the totals of each run,
# the specs that did not pass with a driver from dbc and with the R package's,
# the specs whose outcome the first patch changes,
# and the causes of the specs that did not pass.
# Usage: Rscript summary.R <directory with the outputs of dbitest.R>
dir <- commandArgs(TRUE)[[1]]

read_run <- function(file) {
  lines <- readLines(file)
  value <- function(key) {
    line <- grep(paste0("^", key, ": "), lines, value = TRUE)[[1]]
    sub(paste0("^", key, ": "), "", line)
  }
  heads <- grep("^## ", lines)
  entries <- lapply(seq_along(heads), function(i) {
    end <- if (i < length(heads)) heads[[i + 1]] - 1L else length(lines)
    body <- lines[seq(heads[[i]] + 1L, end)]
    body <- body[nzchar(body)]
    data.frame(
      spec = sub(": .*", "", body),
      outcome = rep(
        sub("^## (\\w+).*", "\\1", lines[[heads[[i]]]]),
        length(body)
      ),
      message = sub("^[^:]*: ", "", body)
    )
  })
  list(
    run = value("Run"),
    totals = vapply(
      c("Specs", "Passed", "Failed", "Errors", "Skipped"),
      function(key) as.integer(value(key)),
      integer(1)
    ),
    specs = do.call(rbind, entries)
  )
}

backends <- c(
  "adbcsqlite",
  "sqlite",
  "duckdb",
  "adbcpostgresql",
  "postgresql",
  "mysql",
  "mysql-old"
)
order <- c(paste0("a-", backends), paste0("b-", backends))

runs <- lapply(
  list.files(dir, pattern = "\\.txt$", full.names = TRUE),
  read_run
)
names(runs) <- vapply(runs, `[[`, "", "run")
runs <- runs[intersect(order, names(runs))]

not_passed <- function(run) {
  specs <- runs[[run]]$specs
  specs[specs$outcome %in% c("failed", "error"), ]
}

# Lists names, or only counts them if there are more than 20
names_or_count <- function(x) {
  if (length(x) > 20L) {
    paste(length(x), "specs")
  } else {
    paste0(length(x), if (length(x) > 0L) ": ", paste(sort(x), collapse = ", "))
  }
}

cat("## Totals\n\n")
cat("Specs that failed, or stopped with an error, are counted once.\n\n")
totals <- data.frame(
  run = names(runs),
  do.call(rbind, lapply(runs, `[[`, "totals")),
  row.names = NULL
)
print(totals, row.names = FALSE)

cat(
  "\n## Skipped specs, by the tweaks of adbi's suite and by DBItest itself\n\n"
)
for (run in names(runs)) {
  specs <- runs[[run]]$specs
  reasons <- specs$message[specs$outcome == "skipped"]
  by_tweak <- grepl("tweak", reasons)
  other <- table(reasons[!by_tweak])
  cat(
    run,
    ": ",
    sum(by_tweak),
    " by tweaks, ",
    sum(!by_tweak),
    " by DBItest",
    if (length(other) > 0L) {
      paste0(" (", paste0(other, " x ", names(other), collapse = ", "), ")")
    },
    "\n",
    sep = ""
  )
}

cat("\n## Specs that failed or stopped with an error, by name\n")
compare <- function(x, y) {
  nx <- not_passed(x)$spec
  ny <- not_passed(y)$spec
  cat("\n### ", x, " and ", y, "\n\n", sep = "")
  cat("In both: ", names_or_count(intersect(nx, ny)), "\n", sep = "")
  cat("Only in ", x, ": ", names_or_count(setdiff(nx, ny)), "\n", sep = "")
  cat("Only in ", y, ": ", names_or_count(setdiff(ny, nx)), "\n", sep = "")
}
for (name in c("a", "b")) {
  compare(paste0(name, "-sqlite"), paste0(name, "-adbcsqlite"))
  compare(paste0(name, "-postgresql"), paste0(name, "-adbcpostgresql"))
  compare(paste0(name, "-mysql"), paste0(name, "-mysql-old"))
}

cat("\n## Specs whose outcome differs between a and b\n")
cat("\na has the second patch only, b both patches.\n")
for (backend in backends) {
  a <- runs[[paste0("a-", backend)]]$specs
  b <- runs[[paste0("b-", backend)]]$specs
  all <- union(a$spec, b$spec)
  outcome_of <- function(specs) {
    out <- specs$outcome[match(all, specs$spec)]
    out[is.na(out)] <- "passed"
    out
  }
  oa <- outcome_of(a)
  ob <- outcome_of(b)
  changed <- which(oa != ob)
  cat("\n### ", backend, ": ", length(changed), "\n", sep = "")
  if (length(changed) > 0L) {
    cat("\n")
    cat(
      paste0(all[changed], ": ", oa[changed], " -> ", ob[changed]),
      sep = "\n"
    )
  }
}

# Causes of the specs that did not pass, each with a pattern of their messages.
# A spec counts for the first cause whose pattern its message matches.
causes <- list(
  list(
    "a numeric value arrives as character, as arrow.opaque{string}",
    paste(
      "arrow\\.opaque",
      "Modes: character, numeric",
      "target is character, current is numeric",
      "character is not double",
      sep = "|"
    )
  ),
  list("PostgreSQL has no type DOUBLE", "type \"double\" does not exist"),
  list(
    "PostgreSQL cannot infer the type of a parameter",
    "could not determine data type of parameter"
  ),
  list(
    "the driver asks for server_uuid, which MariaDB does not have",
    "server_uuid"
  ),
  list(
    "binding several rows at once is not implemented",
    "Binding multiple rows at once is not supported"
  ),
  list(
    "dbDataType() knows no blob type for the driver or connection",
    "dbDataType for blob objects unknown"
  ),
  list("MariaDB rejects CAST(... AS SMALLINT)", "near 'SMALLINT\\)"),
  list(
    "a spec on a closed or invalid connection stops with a serialization error",
    "Serialization Error"
  )
)
cause_names <- vapply(causes, `[[`, "", 1L)

cat("\n## Causes of the specs that failed or stopped with an error, in b\n")
cat("\nEach spec counts for the first cause whose pattern its message matches.")
cat("\nThe others are listed with their messages.\n")
for (run in paste0("b-", backends)) {
  specs <- not_passed(run)
  cause <- rep(NA_character_, nrow(specs))
  for (i in rev(seq_along(causes))) {
    cause[grepl(causes[[i]][[2]], specs$message)] <- cause_names[[i]]
  }
  cat("\n### ", run, ": ", nrow(specs), "\n\n", sep = "")
  counts <- table(factor(cause, levels = cause_names))
  counts <- counts[counts > 0L]
  for (name in names(counts)) {
    cat("- ", name, ": ", counts[[name]], "\n", sep = "")
  }
  other <- specs[is.na(cause), ]
  if (nrow(other) > 0L) {
    cat("- other: ", nrow(other), "\n", sep = "")
    cat(paste0("  - ", other$spec, ": ", other$message), sep = "\n")
  }
}
