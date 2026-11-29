test_that("dbConnect() keeps DBI-level arguments", {
  local_mocked_bindings(dbi_connect_arg_names = function() "dbi_test_arg")
  con <- dbConnect(ArgsDriver(), dbname = "db", dbi_test_arg = 42)
  expect_identical(attr(con, ".dbi", exact = TRUE), list(dbi_test_arg = 42))
  expect_identical(con@dbname, "db")
})

test_that("dbConnect() neither keeps nor evaluates other arguments", {
  local_mocked_bindings(dbi_connect_arg_names = function() "dbi_test_arg")
  count <- 0
  con <- dbConnect(
    ArgsDriver(),
    dbname = "db",
    dbi_test_arg = TRUE,
    other = stop("boom"),
    counted = {
      count <- count + 1
    }
  )
  expect_identical(attr(con, ".dbi", exact = TRUE), list(dbi_test_arg = TRUE))
  expect_identical(count, 0)
})

test_that("dbConnect() leaves the connection alone without DBI-level arguments", {
  local_mocked_bindings(dbi_connect_arg_names = function() "dbi_test_arg")
  con <- dbConnect(ArgsDriver(), dbname = "db", user = "me")
  expect_identical(con, ArgsConnection(dbname = "db"))
  expect_identical(attr(con, ".dbi", exact = TRUE), list())

  con <- dbConnect(ArgsDriver(kind = "noslot"), dbname = "db")
  expect_null(attr(con, ".dbi", exact = TRUE))
})

test_that("dbConnect() skips a DBI-level argument that fails", {
  local_mocked_bindings(
    dbi_connect_arg_names = function() c("dbi_test_arg", "dbi_test_arg2")
  )
  con <- dbConnect(
    ArgsDriver(),
    dbname = "db",
    dbi_test_arg = stop("boom"),
    dbi_test_arg2 = "ok"
  )
  expect_s4_class(con, "ArgsConnection")
  expect_identical(attr(con, ".dbi", exact = TRUE), list(dbi_test_arg2 = "ok"))

  con <- dbConnect(ArgsDriver(), dbname = "db", dbi_test_arg = stop("boom"))
  expect_identical(con, ArgsConnection(dbname = "db"))
})

test_that("dbConnect() keeps DBI-level arguments in connections without the slot", {
  local_mocked_bindings(dbi_connect_arg_names = function() "dbi_test_arg")
  con <- dbConnect(ArgsDriver(kind = "noslot"), dbname = "db", dbi_test_arg = 1)
  expect_identical(attr(con, ".dbi", exact = TRUE), list(dbi_test_arg = 1))
  expect_true(validObject(con))
})

test_that("values that are not connections pass through", {
  # The generic's valueClass rejects them, but set_dbi_args() must not fail
  local_mocked_bindings(dbi_connect_arg_names = function() "dbi_test_arg")
  x <- list(dbname = "db")
  expect_identical(set_dbi_args(x, dbi_test_arg = 1), x)
  expect_identical(set_dbi_args(NULL, dbi_test_arg = 1), NULL)
})

test_that("a wrapper connection leaves the inner connection alone", {
  setClass("ArgsWrapper", contains = "ArgsConnection")
  on.exit(removeClass("ArgsWrapper"), add = TRUE)
  setClass("ArgsWrapperDriver", contains = "DBIDriver")
  on.exit(removeClass("ArgsWrapperDriver"), add = TRUE)

  inner <- NULL
  setMethod("dbConnect", "ArgsWrapperDriver", function(drv, ...) {
    inner <<- dbConnect(ArgsDriver(), dbname = "inner", dbi_test_arg = "inner")
    new("ArgsWrapper", inner)
  })
  on.exit(
    removeMethod("dbConnect", "ArgsWrapperDriver"),
    add = TRUE,
    after = FALSE
  )

  local_mocked_bindings(dbi_connect_arg_names = function() "dbi_test_arg")
  con <- dbConnect(new("ArgsWrapperDriver"), dbi_test_arg = "outer")
  expect_s4_class(con, "ArgsWrapper")
  expect_identical(
    attr(con, ".dbi", exact = TRUE),
    list(dbi_test_arg = "outer")
  )
  expect_identical(
    attr(inner, ".dbi", exact = TRUE),
    list(dbi_test_arg = "inner")
  )
})

test_that("arguments passed to dbConnect() win over connector arguments", {
  local_mocked_bindings(dbi_connect_arg_names = function() "dbi_test_arg")
  cnr <- new(
    "DBIConnector",
    .drv = ArgsDriver(),
    .conn_args = list(dbname = "a", dbi_test_arg = "connector")
  )
  con <- dbConnect(cnr)
  expect_identical(
    attr(con, ".dbi", exact = TRUE),
    list(dbi_test_arg = "connector")
  )

  con <- dbConnect(cnr, dbi_test_arg = "call")
  expect_identical(attr(con, ".dbi", exact = TRUE), list(dbi_test_arg = "call"))
})

test_that("dbi_setting() reads a setting or returns the default", {
  con <- ArgsConnection(dbname = "db")
  expect_identical(dbi_setting(con, "dbi_test_arg", "default"), "default")

  attr(con, ".dbi") <- list(dbi_test_arg = "set", null_arg = NULL)
  expect_identical(dbi_setting(con, "dbi_test_arg", "default"), "set")
  expect_null(dbi_setting(con, "null_arg", "default"))

  attr(con, ".dbi") <- NULL
  expect_identical(dbi_setting(con, "dbi_test_arg", "default"), "default")

  # A connection whose class lacks the slot
  setClass("ArgsNoSlotConnection", representation("VIRTUAL"))
  on.exit(removeClass("ArgsNoSlotConnection"), add = TRUE)
  setClass("ArgsNoSlotConnectionImpl", contains = "ArgsNoSlotConnection")
  on.exit(removeClass("ArgsNoSlotConnectionImpl"), add = TRUE)
  obj <- new("ArgsNoSlotConnectionImpl")
  expect_identical(dbi_setting(obj, "dbi_test_arg", "default"), "default")
})
