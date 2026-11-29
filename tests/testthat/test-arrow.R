test_that("write arrow to sqlite", {
  skip_if_not_installed("nanoarrow")
  skip_if_not_installed("RSQLite")

  con <- dbConnect(RSQLite::SQLite(), ":memory:")
  on.exit(dbDisconnect(con))

  data <- data.frame(
    a = 1:3,
    b = 2.5,
    c = "three",
    stringsAsFactors = FALSE
  )
  data$d <- blob::blob(as.raw(1:10))

  tbl <- nanoarrow::as_nanoarrow_array_stream(data)

  dbCreateTableArrow(con, "data_tbl", tbl)
  dbAppendTableArrow(con, "data_tbl", tbl)

  tbl$release()

  expect_equal(
    dbReadTable(con, "data_tbl"),
    data
  )

  tbl <- nanoarrow::as_nanoarrow_array_stream(data)

  res <- dbWriteTableArrow(con, "data_tbl", tbl, overwrite = TRUE)

  tbl$release()

  expect_equal(
    dbReadTable(con, "data_tbl"),
    data
  )

  expect_equal(
    as.data.frame(dbReadTableArrow(con, "data_tbl")),
    data
  )

  stream <- dbGetQueryArrow(con, "SELECT COUNT(*) FROM data_tbl")
  expect_equal(
    as.data.frame(stream)[[1]],
    nrow(data)
  )
  stream$release()

  res <- dbSendQueryArrow(con, "SELECT COUNT(*) FROM data_tbl")
  expect_equal(
    as.data.frame(dbFetchArrow(res))[[1]],
    nrow(data)
  )
  dbClearResult(res)

  # Implicit test for dbBind()
  tbl <- nanoarrow::as_nanoarrow_array_stream(data["a"])
  stream <- dbGetQueryArrow(
    con,
    "SELECT * FROM data_tbl WHERE a < $a",
    params = tbl
  )
  expect_equal(
    as.data.frame(stream),
    as.data.frame(data[c(1, 1:2), ], row.names = 1:3)
  )
  tbl$release()
})

test_that("dbClearArrowChunk() releases nanoarrow chunks", {
  skip_if_not_installed("nanoarrow")
  skip_if_not_installed("RSQLite")

  con <- dbConnect(RSQLite::SQLite(), ":memory:")
  on.exit(dbDisconnect(con))

  # Large strings (about 1 MB) make reading a freed buffer more likely to fail.
  # Fewer than 256 rows, the chunk size of the default method.
  n <- 200
  data <- data.frame(
    a = seq_len(n),
    b = strrep(letters[seq_len(n) %% 26 + 1], 5000)
  )
  dbWriteTable(con, "data_tbl", data)

  res <- dbSendQueryArrow(con, "SELECT * FROM data_tbl")
  chunk <- dbFetchArrowChunk(res)
  df <- as.data.frame(chunk)

  expect_invisible(out <- dbClearArrowChunk(res, chunk))
  expect_true(out)
  expect_false(nanoarrow::nanoarrow_pointer_is_valid(chunk))
  gc()
  # The converted data frame does not depend on the released chunk
  expect_equal(df, data)

  # Clearing twice is harmless
  expect_true(dbClearArrowChunk(res, chunk))
  expect_error(dbClearArrowChunk(res), "`chunk` is missing")

  # The result set remains valid
  expect_true(dbIsValid(res))
  expect_equal(nrow(as.data.frame(dbFetchArrowChunk(res))), 0L)

  dbClearResult(res)
  # Clearing after dbClearResult() is allowed
  expect_true(dbClearArrowChunk(res, chunk))
})

test_that("dbClearArrowChunk() leaves other chunks unchanged", {
  skip_if_not_installed("nanoarrow")
  skip_if_not_installed("RSQLite")

  con <- dbConnect(RSQLite::SQLite(), ":memory:")
  on.exit(dbDisconnect(con))

  res <- dbSendQueryArrow(con, "SELECT 1 AS a")
  on.exit(dbClearResult(res), add = TRUE, after = FALSE)

  chunk <- data.frame(a = 1:3)
  expect_true(dbClearArrowChunk(res, chunk))
  expect_equal(chunk, data.frame(a = 1:3))
})
