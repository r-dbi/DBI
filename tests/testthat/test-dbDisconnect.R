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

test_that("a package singleton is disconnected on unload", {
  skip_if_not_installed("RSQLite")

  con <- dbConnect(RSQLite::SQLite(), ":memory:")
  package_env <- new.env(parent = emptyenv())
  package_env$con <- con

  reg.finalizer(
    package_env,
    function(env) {
      if (dbIsValid(con)) {
        dbDisconnect(con)
      }
    },
    onexit = TRUE
  )

  on_unload <- function(libpath) {
    has_connection <- exists("con", package_env, inherits = FALSE)
    if (has_connection && dbIsValid(package_env$con)) {
      dbDisconnect(package_env$con)
    }
  }

  on_unload("")
  expect_false(dbIsValid(con))
  on_unload("")
  expect_false(dbIsValid(con))
})
