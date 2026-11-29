test_that("dbConnect() stores the arguments in the connection", {
  con <- dbConnect(ArgsDriver(), dbname = "db", user = "me")
  expect_equal(dbGetConnectArgs(con), list(dbname = "db", user = "me"))
})

test_that("dbConnect() stores unnamed arguments", {
  con <- dbConnect(ArgsDriver(), "db", flag = TRUE)
  expect_equal(dbGetConnectArgs(con), list("db", flag = TRUE))
})

test_that("each connection gets its own state", {
  con1 <- dbConnect(ArgsDriver(), dbname = "a")
  con2 <- dbConnect(ArgsDriver(), dbname = "b")
  expect_false(identical(attr(con1, ".dbi_state"), attr(con2, ".dbi_state")))
  expect_equal(dbGetConnectArgs(con1), list(dbname = "a"))
  expect_equal(dbGetConnectArgs(con2), list(dbname = "b"))
})

test_that("connections not created by dbConnect() have no arguments", {
  con <- ArgsConnection(dbname = "a")
  expect_identical(attr(con, ".dbi_state"), emptyenv())
  expect_equal(dbGetConnectArgs(con), list())
})

test_that("connections without the slot have no arguments", {
  con <- ArgsConnection(dbname = "a")
  attr(con, ".dbi_state") <- NULL
  expect_equal(dbGetConnectArgs(con), list())
})

test_that("dbConnect() stores arguments in connections without the slot", {
  con <- dbConnect(ArgsDriver(kind = "noslot"), dbname = "a")
  expect_equal(dbGetConnectArgs(con), list(dbname = "a"))
})

test_that("dbConnect() stores arguments in reference class connections", {
  con <- dbConnect(ArgsDriver(kind = "ref"), dbname = "a", user = "me")
  expect_equal(con$dbname, "a")
  expect_equal(dbGetConnectArgs(con), list(dbname = "a", user = "me"))
})

test_that("dbConnect() does not fail if an unused argument fails", {
  con <- dbConnect(ArgsDriver(), dbname = "a", other = stop("oops"))
  expect_s4_class(con, "ArgsConnection")
  expect_equal(dbGetConnectArgs(con), list())
})

test_that("dbConnect() does not print or show the arguments", {
  con <- dbConnect(ArgsDriver(), dbname = "a", password = "supersecret")
  expect_false(any(grepl("supersecret", capture.output(show(con)))))
  expect_false(any(grepl("supersecret", capture.output(str(con)))))
})

test_that("dbConnect() keeps connector arguments unevaluated", {
  cnr <- new(
    "DBIConnector",
    .drv = ArgsDriver(),
    .conn_args = list(dbname = "a", password = function() "supersecret")
  )
  con <- dbConnect(cnr, user = "me")

  args <- dbGetConnectArgs(con, eval = FALSE)
  expect_equal(names(args), c("dbname", "password", "user"))
  expect_true(is.function(args$password))

  expect_equal(
    dbGetConnectArgs(con),
    list(dbname = "a", password = "supersecret", user = "me")
  )
})

test_that("dbConnect() lets arguments override connector arguments", {
  cnr <- new(
    "DBIConnector",
    .drv = ArgsDriver(),
    .conn_args = list(dbname = "a")
  )
  con <- dbConnect(cnr, dbname = "b")
  expect_equal(con@dbname, "b")
  expect_equal(dbGetConnectArgs(con), list(dbname = "b"))
})

test_that("dbConnect() stores the arguments with RSQLite", {
  skip_if_not_installed("RSQLite")
  con <- dbConnect(RSQLite::SQLite(), ":memory:", extended_types = TRUE)
  on.exit(dbDisconnect(con))
  expect_equal(
    dbGetConnectArgs(con),
    list(":memory:", extended_types = TRUE)
  )
})

test_that("a wrapper connection does not overwrite the arguments of the inner connection", {
  setClass("ArgsWrapper", contains = "ArgsConnection")
  on.exit(removeClass("ArgsWrapper"), add = TRUE)
  setClass("ArgsWrapperDriver", contains = "DBIDriver")
  on.exit(removeClass("ArgsWrapperDriver"), add = TRUE)

  inner <- NULL
  setMethod("dbConnect", "ArgsWrapperDriver", function(drv, ...) {
    inner <<- dbConnect(ArgsDriver(), dbname = "inner")
    new("ArgsWrapper", inner)
  })
  on.exit(removeMethod("dbConnect", "ArgsWrapperDriver"), add = TRUE)

  con <- dbConnect(new("ArgsWrapperDriver"), dbname = "outer")
  expect_s4_class(con, "ArgsWrapper")
  expect_equal(dbGetConnectArgs(con), list(dbname = "outer"))
  expect_equal(dbGetConnectArgs(inner), list(dbname = "inner"))
})
