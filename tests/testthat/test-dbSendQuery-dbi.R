test_that("dbSendQuery() and dbSendStatement() keep the connection", {
  con <- dbConnect(ArgsDriver(), dbname = "db")

  res <- dbSendQuery(con, "SELECT 1")
  expect_identical(attr(res, ".dbi", exact = TRUE), list(conn = con))
  expect_identical(dbi_connection(res), con)
  expect_true(validObject(res))

  res <- dbSendStatement(con, "DELETE FROM t")
  expect_identical(dbi_connection(res), con)
  expect_true(validObject(res))
})

test_that("dbSendQueryArrow() keeps the connection", {
  skip_if_not_installed("nanoarrow")
  con <- dbConnect(ArgsDriver(kind = "arrow"), dbname = "db")
  res <- dbSendQueryArrow(con, "SELECT 1")
  expect_s4_class(res, "ArgsResultArrow")
  expect_identical(attr(res, ".dbi", exact = TRUE), list(conn = con))
  expect_true(validObject(res))
})

test_that("the default dbSendQueryArrow() keeps the connection twice", {
  skip_if_not_installed("nanoarrow")
  con <- dbConnect(ArgsDriver(), dbname = "db")
  res <- dbSendQueryArrow(con, "SELECT 1")
  expect_s4_class(res, "DBIResultArrowDefault")
  expect_identical(dbi_connection(res), con)
  # The wrapped result keeps it too
  expect_s4_class(res@result, "ArgsResult")
  expect_identical(dbi_connection(res@result), con)
  expect_true(validObject(res))
})

test_that("results without the slot keep the connection", {
  con <- dbConnect(ArgsDriver(), dbname = "noslot")
  res <- dbSendQuery(con, "SELECT 1")
  expect_identical(dbi_connection(res), con)
  expect_true(validObject(res))
})

test_that("dbSendQuery() never fails because of the state DBI keeps", {
  con <- dbConnect(ArgsDriver(), dbname = "db")
  local_mocked_bindings(merge_dbi_state = function(state, values) stop("boom"))
  res <- dbSendQuery(con, "SELECT 1")
  expect_identical(res, ArgsResult(statement = "SELECT 1"))
})

test_that("results keep the connection with RSQLite", {
  skip_if_not_installed("RSQLite")
  con <- dbConnect(RSQLite::SQLite(), ":memory:")
  on.exit(dbDisconnect(con))

  res <- dbSendQuery(con, "SELECT 1 AS a")
  expect_identical(dbi_connection(res), con)
  expect_true(validObject(res))
  expect_identical(dbFetch(res), data.frame(a = 1L))
  dbClearResult(res)

  res <- dbSendStatement(con, "CREATE TABLE t (a)")
  expect_identical(dbi_connection(res), con)
  dbClearResult(res)

  skip_if_not_installed("nanoarrow")
  res <- dbSendQueryArrow(con, "SELECT 1 AS a")
  expect_identical(dbi_connection(res), con)
  expect_true(validObject(res))
  expect_identical(
    as.data.frame(dbFetchArrow(res)),
    data.frame(a = 1L)
  )
  dbClearResult(res)
})
