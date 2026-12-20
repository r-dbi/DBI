# Runs adbi's own tests and its linters on a checkout.
# The tests include the DBItest suite against adbcsqlite.
# Usage: Rscript adbi-checks.R <adbi checkout>
# Install the checkout first, so that the linters see the current namespace.
# Exits with status 1 if a test fails or a linter reports something,
# after printing both.
checkout <- commandArgs(TRUE)[[1]]

cat(
  "adbi: ",
  system2(
    "git",
    c("-C", checkout, "log", "--first-parent", "--format='%h %s'", "-3"),
    stdout = TRUE
  ),
  sep = "\n"
)
cat(
  "ADBI_TEST_BACKEND: ",
  Sys.getenv("ADBI_TEST_BACKEND", "(unset)"),
  "\n",
  sep = ""
)

cat("\n## devtools::test()\n\n")
results <- devtools::test(checkout, reporter = "check", stop_on_failure = FALSE)

cat("\n## lintr::lint_package()\n\n")
lints <- lintr::lint_package(checkout)
cat("Lints: ", length(lints), "\n", sep = "")
if (length(lints) > 0L) {
  print(lints)
}

tests <- as.data.frame(results)
if (any(tests$failed > 0L | tests$error) || length(lints) > 0L) {
  quit(status = 1L)
}
