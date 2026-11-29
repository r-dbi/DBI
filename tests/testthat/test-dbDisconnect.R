test_that("a finalizer can disconnect a captured package connection", {
  skip_if_not_installed("RSQLite")

  con <- dbConnect(RSQLite::SQLite(), ":memory:")
  owner <- new.env(parent = emptyenv())
  owner$con <- con

  reg.finalizer(
    owner,
    function(env) {
      if (dbIsValid(con)) {
        dbDisconnect(con)
      }
    },
    onexit = TRUE
  )

  rm(owner)
  invisible(gc())

  expect_false(dbIsValid(con))
})
