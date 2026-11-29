# nocov start

# Extra items for the release checklist.
# `usethis::use_release_issue()` looks up this unexported function in the namespace
# and adds its bullets to the checklist it generates.
release_bullets <- function() {
  # c() keeps the list of bullets ready for another one.
  # nolint next: unnecessary_concatenation_linter.
  c(
    "If DBItest changed since DBI's last CRAN release, release DBItest first, then raise the DBItest version that DBI suggests in DESCRIPTION and update the specification mirrored here from the released DBItest: with it installed, run `devtools::document()` to regenerate the `@inherit` and `@inheritSection DBItest::spec_*` sections in `man/`, then run the tests locally (not on CI), where `tests/testthat/helper-dev.R` rebuilds `vignettes/spec.html` and `vignettes/spec.md` from `man/`"
  )
}

# nocov end
