test_that("dbConnect() keeps the driver", {
  drv <- ArgsDriver()
  con <- dbConnect(drv, dbname = "db")
  expect_identical(attr(con, ".dbi", exact = TRUE), list(drv = drv))
  expect_identical(dbi_driver(con), drv)
  expect_identical(con@dbname, "db")
  expect_true(validObject(con))
})

test_that("dbConnect() keeps DBI-level arguments", {
  local_mocked_bindings(dbi_connect_arg_names = function() "dbi_test_arg")
  con <- dbConnect(ArgsDriver(), dbname = "db", dbi_test_arg = 42)
  expect_identical(
    attr(con, ".dbi", exact = TRUE),
    list(drv = ArgsDriver(), dbi_test_arg = 42)
  )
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
  expect_identical(
    attr(con, ".dbi", exact = TRUE),
    list(drv = ArgsDriver(), dbi_test_arg = TRUE)
  )
  expect_identical(count, 0)
})

test_that("dbConnect() keeps only the driver without DBI-level arguments", {
  local_mocked_bindings(dbi_connect_arg_names = function() "dbi_test_arg")
  con <- dbConnect(ArgsDriver(), "db", user = "me")
  expect_identical(attr(con, ".dbi", exact = TRUE), list(drv = ArgsDriver()))
  attr(con, ".dbi") <- list()
  expect_identical(con, ArgsConnection(dbname = "db"))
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
  expect_identical(
    attr(con, ".dbi", exact = TRUE),
    list(drv = ArgsDriver(), dbi_test_arg2 = "ok")
  )
})

test_that("dbConnect() never fails because of the state DBI keeps", {
  local_mocked_bindings(dbi_connect_arg_names = function() stop("boom"))
  con <- dbConnect(ArgsDriver(), dbname = "db", dbi_test_arg = 1)
  expect_identical(attr(con, ".dbi", exact = TRUE), list(drv = ArgsDriver()))

  local_mocked_bindings(merge_dbi_state = function(state, values) stop("boom"))
  con <- dbConnect(ArgsDriver(), dbname = "db")
  expect_identical(con, ArgsConnection(dbname = "db"))
})

test_that("DBI's state survives a classed list written by a backend", {
  con <- ArgsConnection(dbname = "db")
  attr(con, ".dbi") <- data.frame(a = 1)
  res <- set_dbi_state(con, list(drv = 1))
  expect_identical(attr(res, ".dbi", exact = TRUE)$drv, 1)
})

test_that("dbConnect() keeps the state in connections without the slot", {
  local_mocked_bindings(dbi_connect_arg_names = function() "dbi_test_arg")
  drv <- ArgsDriver(kind = "noslot")
  con <- dbConnect(drv, dbname = "db", dbi_test_arg = 1)
  expect_identical(
    attr(con, ".dbi", exact = TRUE),
    list(drv = drv, dbi_test_arg = 1)
  )
  expect_identical(dbi_driver(con), drv)
  expect_true(validObject(con))
})

test_that("values that are not connections or results pass through", {
  # The generics' valueClass rejects them, but set_dbi_state() must not fail
  x <- list(dbname = "db")
  expect_identical(set_dbi_state(x, list(drv = 1)), x)
  expect_identical(set_dbi_state(NULL, list(drv = 1)), NULL)
  drv <- ArgsDriver()
  expect_identical(set_dbi_state(drv, list(drv = 1)), drv)
})

test_that("set_dbi_state() keeps values that are stored already", {
  drv <- ArgsDriver()
  con <- dbConnect(drv, dbname = "db")
  local_mocked_bindings(merge_dbi_state = function(state, values) stop("boom"))
  # merge_dbi_state() is not called, so the object keeps its state
  expect_identical(set_dbi_state(con, list(drv = drv)), con)
  expect_identical(set_dbi_state(con, list()), con)
  expect_identical(dbi_driver(con), drv)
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
  drv <- new("ArgsWrapperDriver")
  con <- dbConnect(drv, dbi_test_arg = "outer")
  expect_s4_class(con, "ArgsWrapper")
  expect_identical(
    attr(con, ".dbi", exact = TRUE),
    list(drv = drv, dbi_test_arg = "outer")
  )
  expect_identical(
    attr(inner, ".dbi", exact = TRUE),
    list(drv = ArgsDriver(), dbi_test_arg = "inner")
  )
})

test_that("a connection from a connector keeps the inner driver", {
  drv <- ArgsDriver()
  cnr <- new(
    "DBIConnector",
    .drv = drv,
    .conn_args = list(dbname = "a", password = "secret")
  )
  con <- dbConnect(cnr)
  expect_identical(con@dbname, "a")
  expect_identical(attr(con, ".dbi", exact = TRUE), list(drv = drv))
  expect_identical(dbi_driver(con), drv)

  # A clone of such a connection keeps the inner driver, too
  expect_identical(dbi_driver(dbConnect(con)), drv)

  # Nothing is kept for a connector without a driver
  attr(cnr, ".drv") <- NULL
  expect_identical(dbi_connect_driver(cnr), list())
})

test_that("a connection from a connector keeps DBI-level arguments", {
  local_mocked_bindings(dbi_connect_arg_names = function() "dbi_test_arg")
  drv <- ArgsDriver()
  cnr <- new(
    "DBIConnector",
    .drv = drv,
    .conn_args = list(dbname = "a", dbi_test_arg = "connector")
  )
  con <- dbConnect(cnr)
  expect_identical(
    attr(con, ".dbi", exact = TRUE),
    list(drv = drv, dbi_test_arg = "connector")
  )
  expect_identical(dbi_driver(con), drv)

  # Arguments passed to dbConnect() win over connector arguments
  con <- dbConnect(cnr, dbi_test_arg = "call")
  expect_identical(
    attr(con, ".dbi", exact = TRUE),
    list(drv = drv, dbi_test_arg = "call")
  )
})

test_that("a connector that wraps a connector or a connection is unwrapped fully", {
  drv <- ArgsDriver()
  inner <- new("DBIConnector", .drv = drv, .conn_args = list(password = "a"))
  outer <- new("DBIConnector", .drv = drv, .conn_args = list())
  attr(outer, ".drv") <- inner
  expect_identical(dbi_connect_driver(outer), list(drv = drv))

  con <- dbConnect(drv, dbname = "db")
  cnr <- new("DBIConnector", .drv = drv, .conn_args = list())
  attr(cnr, ".drv") <- con
  expect_identical(dbi_connect_driver(cnr), list(drv = drv))

  # A deep chain of connectors is not followed forever,
  # and nothing is kept
  deep <- inner
  for (i in 1:10) {
    wrapper <- new("DBIConnector", .drv = drv, .conn_args = list())
    attr(wrapper, ".drv") <- deep
    deep <- wrapper
  }
  expect_identical(dbi_connect_driver(deep), list())
})

test_that("a connector's credentials are not kept by connections and results", {
  skip_if_not_installed("RSQLite")

  cnr <- new(
    "DBIConnector",
    .drv = RSQLite::SQLite(),
    .conn_args = list(dbname = ":memory:", password = "s3cr3t")
  )
  con <- dbConnect(cnr)
  on.exit(dbDisconnect(con), add = TRUE)
  res <- dbSendQuery(con, "SELECT 1")
  on.exit(dbClearResult(res), add = TRUE, after = FALSE)

  expect_length(grepRaw("s3cr3t", serialize(con, NULL)), 0)
  expect_length(grepRaw("s3cr3t", serialize(res, NULL)), 0)
})

test_that("a clone keeps the driver of the original connection", {
  drv <- ArgsDriver()
  c1 <- dbConnect(drv, dbname = "db")
  c2 <- dbConnect(c1)
  expect_identical(dbi_driver(c2), drv)
  expect_false(is(dbi_driver(c2), "DBIConnection"))

  # A clone of a clone, too
  c3 <- dbConnect(c2)
  expect_identical(dbi_driver(c3), drv)

  # A connection without a driver gives a clone without a driver
  attr(c1, ".dbi") <- list()
  expect_null(dbi_driver(dbConnect(c1)))
})

test_that("a clone does not keep the original connection alive", {
  finalized <- FALSE
  clone <- local({
    token <- new.env()
    reg.finalizer(token, function(e) finalized <<- TRUE)
    c1 <- dbConnect(ArgsDriver(), dbname = "db")
    attr(c1, "token") <- token
    dbConnect(c1)
  })
  gc()
  expect_true(finalized)
  expect_s4_class(clone, "ArgsConnection")
})

test_that("dbi_setting() reads a setting or returns the default", {
  con <- ArgsConnection(dbname = "db")
  expect_identical(dbi_setting(con, "dbi_test_arg", "default"), "default")
  expect_null(dbi_driver(con))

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
  expect_null(dbi_driver(obj))
  expect_null(dbi_connection(obj))
})

test_that("dbConnect() keeps the driver with RSQLite", {
  skip_if_not_installed("RSQLite")
  drv <- RSQLite::SQLite()
  con <- dbConnect(drv, ":memory:")
  on.exit(dbDisconnect(con))
  expect_identical(dbi_driver(con), drv)
  expect_true(validObject(con))
})

test_that("a clone keeps the driver of the original connection with RSQLite", {
  skip_if_not_installed("RSQLite")
  drv <- RSQLite::SQLite()
  c1 <- dbConnect(drv, tempfile())
  on.exit(dbDisconnect(c1))
  c2 <- dbConnect(c1)
  on.exit(dbDisconnect(c2), add = TRUE)
  expect_identical(dbi_driver(c2), dbi_driver(c1))
  expect_false(is(dbi_driver(c2), "DBIConnection"))
})

test_that("a DBI-level argument can never be named drv or conn", {
  local_mocked_bindings(dbi_connect_arg_names = function() {
    c("drv", "conn", "dbi_test_arg")
  })
  expect_identical(
    dbi_connect_args(drv = 1, conn = 2, dbi_test_arg = 3),
    list(dbi_test_arg = 3)
  )
})
