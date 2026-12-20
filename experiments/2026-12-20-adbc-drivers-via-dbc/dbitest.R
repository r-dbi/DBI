# Runs adbi's DBItest suite from a checkout,
# against the backend that ADBI_TEST_BACKEND names,
# and prints the outcome of every spec that did not pass.
# Usage: NOT_CRAN=true Rscript dbitest.R <adbi checkout> <label>
# test_local() loads the checkout with load_all(),
# so the suite sees adbi's internal functions.
# Each spec ends in the first of these that applies:
# error if it stopped with an error, failed if an expectation failed,
# skipped if it called skip(), passed otherwise.
# DBItest reports the specs on adbi's skip list in one "skipped tests" block
# per group, which is not counted as a spec.
args <- commandArgs(TRUE)
checkout <- args[[1]]
label <- args[[2]]

results <- testthat::test_local(
  checkout,
  filter = "DBItest",
  reporter = "silent",
  stop_on_failure = FALSE,
  stop_on_warning = FALSE
)

# A message on one line, its lines separated by " / ",
# without the classes of the condition and the call
# that testthat puts before the message of an error,
# with the random part of DBItest's table names replaced,
# and cut after 300 characters
one_line <- function(x) {
  lines <- strsplit(trimws(x), "\n", fixed = TRUE)[[1]]
  lines <- trimws(lines[
    !grepl("^<[^>]*/condition>$", lines) & nzchar(trimws(lines))
  ])
  lines <- sub("^Error in `[^`]*`: ", "", lines)
  line <- gsub("\\s+", " ", paste(lines, collapse = " / "))
  line <- gsub("dbit[a-z]{10}", "dbit<random>", line)
  if (nchar(line) > 300L) paste0(substr(line, 1L, 297L), "...") else line
}

outcomes <- do.call(
  rbind,
  lapply(results, function(test) {
    kind <- function(cls) {
      Filter(function(e) inherits(e, cls), test$results)
    }
    first <- NULL
    for (outcome in c("error", "failure", "skip")) {
      found <- kind(paste0("expectation_", outcome))
      if (length(found) > 0L) {
        first <- found[[1]]
        break
      }
    }
    data.frame(
      test = test$test,
      outcome = if (is.null(first)) "passed" else outcome,
      message = if (is.null(first)) "" else one_line(conditionMessage(first))
    )
  })
)

if (is.null(outcomes)) {
  outcomes <- data.frame(
    test = character(),
    outcome = character(),
    message = character()
  )
}
outcomes$outcome[outcomes$outcome == "failure"] <- "failed"
outcomes$outcome[outcomes$outcome == "skip"] <- "skipped"
outcomes$spec <- sub("^DBItest\\[adbi\\]: [^:]+: ", "", outcomes$test)
specs <- outcomes[outcomes$spec != "skipped tests", ]

cat("Run: ", label, "\n", sep = "")
cat(
  "ADBI_TEST_BACKEND: ",
  Sys.getenv("ADBI_TEST_BACKEND", "(unset)"),
  "\n",
  sep = ""
)
cat(
  "adbi: ",
  system2("git", c("-C", checkout, "log", "-1", "--format=%h"), stdout = TRUE),
  "\n",
  sep = ""
)
cat("Specs: ", nrow(specs), "\n", sep = "")
cat("Passed: ", sum(specs$outcome == "passed"), "\n", sep = "")
cat("Failed: ", sum(specs$outcome == "failed"), "\n", sep = "")
cat("Errors: ", sum(specs$outcome == "error"), "\n", sep = "")
cat("Skipped: ", sum(specs$outcome == "skipped"), "\n", sep = "")

for (outcome in c("failed", "error", "skipped")) {
  these <- specs[specs$outcome == outcome, ]
  cat("\n## ", outcome, " (", nrow(these), ")\n\n", sep = "")
  if (nrow(these) > 0L) {
    cat(paste0(these$spec, ": ", these$message), sep = "\n")
  }
}
