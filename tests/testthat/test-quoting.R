test_that("NA becomes NULL", {
  expect_equal(dbQuoteString(ANSI(), NA_character_), SQL("NULL"))
})

test_that("strings surrounded by '", {
  expect_equal(dbQuoteString(ANSI(), "x"), SQL("'x'"))
})

test_that("single quotes are doubled surrounded by '", {
  expect_equal(dbQuoteString(ANSI(), "It's"), SQL("'It''s'"))
})

test_that("special chars are escaped", {
  expect_equal(dbQuoteString(ANSI(), "\n"), SQL("'\n'"))
})

test_that("dbQuoteString() keeps names", {
  expect_equal(
    dbQuoteString(ANSI(), c(a = "x", b = NA)),
    SQL(c("'x'", "NULL"), names = c("a", "b"))
  )
  expect_equal(
    dbQuoteString(ANSI(), setNames(character(), character())),
    SQL(character(), names = character())
  )
  expect_null(names(dbQuoteString(ANSI(), c("x", "y"))))
})

test_that("dbQuoteLiteral() keeps names for atomic input", {
  expect_equal(
    dbQuoteLiteral(ANSI(), c(a = 1L, b = NA)),
    SQL(c("1", "NULL"), names = c("a", "b"))
  )
  expect_equal(
    dbQuoteLiteral(ANSI(), c(a = TRUE, b = NA)),
    SQL(c("1", "NULL"), names = c("a", "b"))
  )
  expect_equal(
    dbQuoteLiteral(ANSI(), c(a = 1.5)),
    SQL("1.5", names = "a")
  )
  expect_equal(
    dbQuoteLiteral(ANSI(), c(a = "x")),
    SQL("'x'", names = "a")
  )
  expect_equal(
    dbQuoteLiteral(ANSI(), factor(c(a = "x"))),
    SQL("'x'", names = "a")
  )
  expect_equal(
    dbQuoteLiteral(ANSI(), as.Date(c(a = "2020-01-01"))),
    SQL("'2020-01-01'", names = "a")
  )
  expect_named(
    dbQuoteLiteral(ANSI(), as.POSIXct(c(a = "2020-01-01"), tz = "UTC")),
    "a"
  )
  expect_equal(
    dbQuoteLiteral(ANSI(), as.difftime(c(a = 60), units = "secs")),
    SQL("'00:01:00'", names = "a")
  )
  expect_equal(
    dbQuoteLiteral(ANSI(), list(a = as.raw(1))),
    SQL("X'01'", names = "a")
  )
  expect_null(names(dbQuoteLiteral(ANSI(), 1:2)))
})

test_that("names do not reach the SQL text", {
  expect_equal(
    sqlInterpolate(ANSI(), "SELECT ?a, ?b", a = c(x = 1), b = c(y = "z")),
    SQL("SELECT 1, 'z'")
  )
  expect_equal(
    sqlAppendTable(
      ANSI(),
      "t",
      list(a = c(x = 1, y = 2), b = c(u = "p", v = "q")),
      row.names = FALSE
    ),
    SQL("INSERT INTO \"t\"\n  (\"a\", \"b\")\nVALUES\n  (1, 'p'),\n  (2, 'q')")
  )
})
