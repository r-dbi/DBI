# Checks what README.md claims: Rscript prototype.R
# Part 1 is code that DBI could offer to back ends, in base R.
# Part 2 is a back end that uses it: a subclass of duckdb,
# since no back end has implemented the proposal.
# Needs DBI, duckdb, RSQLite, nanoarrow, bit64, blob, hms, tibble, and vctrs.

library(DBI)
library(duckdb)

# Part 1: names and prototypes ------------------------------------------------

# Aliases for all back ends, which add their own
aliases <- c(INT = "INTEGER", DEC = "DECIMAL", CHAR = "CHARACTER")
aliases[c("VARCHAR", "CLOB")] <- c(
  "CHARACTER VARYING",
  "CHARACTER LARGE OBJECT"
)
aliases[c("VARBINARY", "BLOB")] <- c("BINARY VARYING", "BINARY LARGE OBJECT")
aliases[c("STRUCT", "LIST")] <- c("ROW", "ARRAY")
containers <- c("ROW", "ARRAY", "ENUM")

# `db` is what a back end knows about its database:
# defaults, aliases, enums, composites, domains, other types,
# and the precision of numbers that do not declare one
read_type <- function(type, db) {
  type <- trimws(type)
  pattern <- '^("([^"]|"")+").*'
  quoted <- if (grepl(pattern, type)) sub(pattern, "\\1", type) else ""
  rest <- toupper(trimws(substring(type, nchar(quoted) + 1)))
  rest <- sub("^INTERVAL\\b[^[]*", "INTERVAL", gsub("\\s+", " ", rest))
  brackets <- "( ?\\[ ?[0-9]* ?\\])+$"
  array <- grepl(brackets, rest)
  rest <- sub(brackets, "", rest)
  has_par <- grepl("[(].+[)]", rest)
  par <- if (has_par) gsub("^[^(]*[(]|[)][^)]*$| ", "", rest) else NA
  name <- trimws(gsub("\\s+", " ", sub("[(].+[)]", " ", rest)))
  name <- sub(" WITHOUT TIME ZONE$", "", name)
  if (quoted != "") {
    # Here, as in Postgres, "color" is color, but "Mood" keeps case and quotes
    plain <- toupper(gsub('"', "", quoted))
    users <- names(c(db$enums, db$composites, db$domains))
    needless <- quoted == tolower(quoted) && plain %in% users
    name <- paste0(if (needless) plain else quoted, name)
  } else if (name %in% names(db$aliases)) {
    name <- db$aliases[[name]]
  }
  if (name %in% names(db$domains)) {
    type <- read_type(db$domains[[name]], db)
    type$domain <- paste0(db$domains[[name]], if (array) "[]")
    type$array <- type$array || array
    return(type)
  }
  bound <- if (grepl("^[0-9]+(,-?[0-9]+)?$", par)) sub(",.*", "", par) else NA
  known <- c(names(db$defaults), names(db$enums), names(db$composites))
  known <- name %in% c(known, db$other) && !(array && name %in% containers)
  # Only types of the database itself may have parameters like `Point`
  known <- known && (is.na(par) || !is.na(bound) || name %in% db$other)
  list(
    name = name,
    array = array,
    par = par,
    bound = as.numeric(bound),
    known = known
  )
}

kind_of <- function(type, db) {
  if (type$array) {
    "ARRAY"
  } else if (type$name %in% names(db$composites)) {
    "ROW"
  } else if (type$name %in% names(db$enums)) {
    "ENUM"
  } else {
    type$name
  }
}

matches <- function(entry, column, db) {
  if (entry$name %in% containers) {
    return(entry$name == kind_of(column, db))
  }
  if (entry$name != column$name || entry$array != column$array) {
    return(FALSE)
  }
  if (is.na(entry$par) || entry$par %in% column$par) {
    return(TRUE)
  }
  bound <- if (is.na(column$par)) db$precision else column$bound
  entry$name %in%
    c("NUMERIC", "DECIMAL", "DECFLOAT") &&
    isTRUE(bound >= entry$bound)
}

is_covered <- function(type, earlier, db) {
  covers <- function(entry) {
    (is.na(entry$par) || !is.na(type$par)) && matches(entry, type, db)
  }
  any(vapply(earlier, covers, NA))
}

# What data.frame() and factor() leave open comes from the database
prototype_for <- function(column, entries, keys, db) {
  hit <- Position(function(key) matches(key, column, db), keys)
  if (is.na(hit)) {
    return(character())
  }
  out <- entries[[hit]]
  kind <- kind_of(column, db)
  if (kind == "ROW" && is.data.frame(out) && length(out) == 0) {
    fields <- lapply(db$composites[[column$name]], read_type, db)
    fields <- lapply(fields, prototype_for, entries, keys, db)
    out[names(fields)] <- fields
  } else if (kind == "ENUM" && is.factor(out) && nlevels(out) == 0) {
    levels <- db$enums[[column$name]]
    out <- factor(levels = levels, ordered = is.ordered(out))
  }
  out
}

# Conversions that every back end has. It may allow more.
fits <- function(prototype, type, db) {
  if (is.null(prototype) || NROW(prototype) > 0) {
    return(FALSE)
  }
  fields <- names(db$composites[[type$name]])
  default <- db$defaults[[type$name]]
  is.character(prototype) ||
    switch(
      kind_of(type, db),
      ROW = is.data.frame(prototype) &&
        (length(prototype) == 0 || identical(names(prototype), fields)),
      ARRAY = is.list(prototype) && !is.data.frame(prototype),
      ENUM = is.factor(prototype),
      !is.null(default) &&
        (is.numeric(default) &&
          is.numeric(prototype) ||
          inherits(prototype, class(default)[[1]]))
    )
}

# dbPrototypes() and the check of `types`
look_up <- function(type, types, db) {
  read <- function(names) lapply(names, read_type, db)
  fail_unknown <- function(names, read) {
    unknown <- names[!vapply(read, `[[`, NA, "known")]
    if (length(unknown) > 0) {
      stop("Unknown types: ", paste(unknown, collapse = ", "), call. = FALSE)
    }
  }
  names <- as.character(names(types))
  stopifnot("Each entry needs a name" = sum(names != "") == length(types))
  keys <- read(names)
  base <- lapply(keys, `[[`, "domain")
  domain <- lengths(base) > 0
  if (any(domain)) {
    text <- paste(names[domain], "is", base[domain], collapse = ", ")
    stop("Use the base types of domains: ", text, call. = FALSE)
  }
  fail_unknown(names, keys)
  covered <- function(i) is_covered(keys[[i]], keys[seq_len(i - 1)], db)
  stopifnot(
    "This prototype does not fit its type" = as.logical(
      Map(fits, types, keys, list(db))
    ),
    "An earlier entry covers this one" = !vapply(seq_along(keys), covered, NA)
  )
  default_keys <- read(names(db$defaults))
  keep <- !vapply(default_keys, is_covered, NA, keys, db)
  entries <- c(types, db$defaults[keep])
  if (is.null(type)) {
    return(entries)
  }
  columns <- read(type)
  fail_unknown(type, columns)
  keys <- c(keys, default_keys[keep])
  out <- lapply(columns, prototype_for, entries, keys, db)
  names(out) <- type
  out
}

# Part 2: a back end on top of duckdb -----------------------------------------

# The defaults are the first two columns of the table in README.md
script <- sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE))
readme <- readLines(file.path(dirname(script), "README.md"))
cells <- strsplit(grep("^[|] `", readme, value = TRUE), " *[|] *")
base <- list()
for (row in cells) {
  for (name in strsplit(gsub("`", "", row[[2]]), ", ")[[1]]) {
    code <- sub("^`([^`]*)`.*", "\\1", row[[3]])
    base[[name]] <- eval(parse(text = code))
  }
}

duck <- list(defaults = base, aliases = aliases, precision = 18)
duck$aliases[c("DOUBLE", "FLOAT")] <- c("DOUBLE PRECISION", "REAL")
duck$defaults[c("NUMERIC", "FLOAT")] <- NULL
duck$defaults$BIGINT <- bit64::integer64() # The class that BIGINT needs
small <- c("TINYINT", "UTINYINT", "USMALLINT")
duck$defaults[small] <- list(integer())
duck$defaults[c("UINTEGER", "HUGEINT")] <- list(double())
# All other names come from duckdb, and their types are text
raw <- dbConnect(duckdb::duckdb(shared_home = FALSE))
catalog <- dbGetQuery(raw, "SELECT type_name, logical_type FROM duckdb_types()")
dbDisconnect(raw, shutdown = TRUE)
type <- catalog$logical_type
known <- type %in% names(duck$aliases)
type[known] <- duck$aliases[type[known]]
names(type) <- toupper(catalog$type_name)
type <- type[names(type) != type]
duck$aliases[names(type)] <- type
duck$other <- setdiff(catalog$logical_type, names(duck$defaults))

setClass("TypedDriver", contains = "duckdb_driver")
setClass(
  "TypedConnection",
  contains = "duckdb_connection",
  slots = c(types = "list")
)
setClass(
  "TypedResult",
  contains = "duckdb_result",
  slots = c(prototypes = "list")
)

invisible(setGeneric("dbPrototypes", function(conn, type = NULL, ...) {
  standardGeneric("dbPrototypes")
}))
setMethod("dbPrototypes", "TypedConnection", function(conn, type = NULL, ...) {
  look_up(type, conn@types, duck)
})

setMethod("dbConnect", "TypedDriver", function(drv, ..., types = list()) {
  look_up(NULL, types, duck) # Fails before connecting
  drv <- duckdb::duckdb(shared_home = FALSE)
  con <- dbConnect(drv, ..., bigint = "integer64")
  new("TypedConnection", con, types = types)
})

# What the generic dbConnect() of DBI could add
connect <- function(drv, ...) {
  con <- dbConnect(drv, ...)
  if ("types" %in% names(list(...)) && !hasMethod("dbPrototypes", class(con))) {
    warning("This back end ignores `types`.", call. = FALSE)
  }
  con
}

# The types of columns as duckdb names them, without fields and labels
describe <- function(raw, statement, ...) {
  columns <- dbGetQuery(raw, paste("DESCRIBE", statement), ...)
  type <- gsub("^\"|\"$", "", columns$column_type)
  nested <- "^(ENUM|STRUCT|MAP|UNION)[(].*"
  type <- sub(paste0(nested, "\\]$"), "ARRAY", type)
  columns$column_type <- sub(nested, "\\1", type)
  columns
}

# How the database converts to text, or to BIGINT with text for what is too
# large, so that no digit is lost
select <- function(prototype, type, i) {
  text <- sprintf("CAST(#%d AS VARCHAR)", i)
  if (is.character(prototype)) {
    text
  } else if (inherits(prototype, "integer64") && type != "BIGINT") {
    big <- sprintf("CAST(TRY_CAST(#%d AS BIGINT) AS VARCHAR)", i)
    sprintf("COALESCE(%s, %s)", big, text)
  } else {
    paste0("#", i)
  }
}

# `use_types = FALSE` is for DBI's Arrow method
setMethod(
  "dbSendQuery",
  c("TypedConnection", "character"),
  function(
    conn,
    statement,
    params = NULL,
    ...,
    ptype = NULL,
    use_types = TRUE
  ) {
    raw <- as(conn, "duckdb_connection")
    statement <- sub(";\\s*$", "", statement)
    first <- if (!is.null(params)) lapply(params, `[`, 1)
    columns <- tryCatch(
      describe(raw, statement, params = first, ...),
      error = function(e) NULL
    )
    if (is.null(columns)) {
      return(dbSendQuery(raw, statement, params = params, ...)) # Not a query, or an error
    }
    types <- if (use_types) conn@types else list()
    prototypes <- look_up(columns$column_type, types, duck)
    at <- lapply(names(ptype), function(x) which(columns$column_name == x))
    ok <- length(at) == length(ptype) && all(lengths(at) == 1)
    stopifnot(
      "Each name must match exactly one column" = ok && !anyDuplicated(at)
    )
    at <- unlist(at)
    keys <- lapply(columns$column_type[at], read_type, duck)
    stopifnot(
      "This prototype does not fit its column" = as.logical(
        Map(fits, ptype, keys, list(duck))
      )
    )
    prototypes[at] <- ptype
    value <- Map(select, prototypes, columns$column_type, seq_along(prototypes))
    value <- paste(value, "AS", dbQuoteIdentifier(raw, columns$column_name))
    value <- paste(value, collapse = ", ")
    statement <- paste0("SELECT ", value, " FROM (", statement, "\n)")
    res <- dbSendQuery(raw, statement, params = params, ...)
    new("TypedResult", res, prototypes = unname(prototypes))
  }
)

setMethod("dbFetch", "TypedResult", function(res, n = -1, ...) {
  data <- dbFetch(as(res, "duckdb_result"), n = n)
  data[] <- Map(convert, data, res@prototypes)
  data
})

setMethod("dbColumnInfo", "TypedResult", function(res, ...) {
  info <- dbColumnInfo(as(res, "duckdb_result"))
  info$type <- vapply(res@prototypes, function(x) class(x)[[1]], "")
  info
})

setMethod(
  "dbReadTable",
  c("TypedConnection", "character"),
  function(conn, name, ...) {
    name <- dbQuoteIdentifier(conn, name)
    dbGetQuery(conn, paste("SELECT * FROM", name), ...)
  }
)

# Outside of the range is `NA`, inexact is the nearest value.
# Elements of arrays and fields of structs stay as they are.
convert <- function(x, to) {
  if (is.numeric(to)) {
    return(convert_number(x, to))
  } else if (inherits(to, "hms")) {
    x <- hms::as_hms(x)
  } else if (inherits(to, "difftime")) {
    units(x) <- units(to)
  } else if (inherits(to, "POSIXct") && !is.null(attr(to, "tzone"))) {
    attr(x, "tzone") <- attr(to, "tzone")
  } else if (inherits(to, "blob")) {
    x <- blob::as_blob(x)
  } else if (inherits(to, "vctrs_list_of")) {
    x <- vctrs::as_list_of(x, .ptype = attr(to, "ptype"))
  } else if (is.data.frame(to)) {
    class(x) <- class(to)
  } else if (is.factor(to)) {
    levels <- if (nlevels(to) > 0) levels(to) else levels(x)
    out <- factor(as.character(x), levels, ordered = is.ordered(to))
    warn_lossy(sum(is.na(out) & !is.na(x)))
    x <- out
  } else if (is.character(to)) {
    attributes(x) <- attributes(to)
  }
  x
}

warn_lossy <- function(range, rounded = 0) {
  if (range + rounded > 0) {
    text <- sprintf("%d values became `NA`, %d were rounded", range, rounded)
    warning(warningCondition(text, class = "dbi_warning_lossy"))
  }
}

convert_number <- function(x, to) {
  if (identical(class(x), class(to))) {
    return(x)
  }
  if (inherits(to, "integer64")) {
    out <- suppressWarnings(bit64::as.integer64(x)) # From text, see select()
  } else {
    out <- suppressWarnings(as.numeric(x))
    if (is.integer(to)) {
      out <- suppressWarnings(as.integer(round(out)))
    }
  }
  rounded <- 0
  if (inherits(x, "integer64")) {
    back <- suppressWarnings(bit64::as.integer64(out))
    rounded <- sum(!is.na(x) & !is.na(out) & !(back == x) %in% TRUE)
  }
  warn_lossy(sum(is.na(out) & !is.na(x)), rounded)
  out
}

# The examples ----------------------------------------------------------------

fails <- function(expr, message) {
  out <- try(expr, silent = TRUE)
  inherits(out, "try-error") && grepl(message, out, fixed = TRUE)
}
# The message of a lossy conversion, or ""
warns <- function(expr) {
  message <- ""
  withCallingHandlers(expr, dbi_warning_lossy = function(e) {
    message <<- conditionMessage(e)
    invokeRestart("muffleWarning")
  })
  message
}
quiet <- suppressWarnings

drv <- new("TypedDriver", duckdb::duckdb(shared_home = FALSE))

plain <- dbConnect(drv)
con <- dbConnect(drv, types = list(NUMERIC = character(), BIGINT = double()))
for (x in list(plain, con)) {
  dbExecute(x, "CREATE TABLE t (id BIGINT, price NUMERIC(38, 2), start TIME)")
  dbExecute(x, "INSERT INTO t VALUES (7, 12345678901234567.89, '12:34:56')")
}

cat("\nWithout `types`:\n")
print(dbReadTable(plain, "t"), digits = 22)
cat("\nWith `types`:\n")
print(dbReadTable(con, "t"))
cat("\nWith `ptype`:\n")
ptype <- list(id = character(), start = hms::hms())
print(dbGetQuery(con, "SELECT id, start FROM t", ptype = ptype))
cat("\ndbPrototypes():\n")
str(dbPrototypes(con, c("int8", "Numeric(38, 2)")))

is_like <- function(data, ...) {
  identical(lapply(data, class), lapply(list(...), class))
}
query <- function(con, value, ...) {
  dbGetQuery(con, paste("SELECT", value, "AS x"), ...)$x
}
none <- "SELECT id, start FROM t WHERE false"
res <- dbSendQuery(con, "SELECT id, price, start FROM t")
info <- dbColumnInfo(res)
dbClearResult(res)
res <- dbSendQuery(con, "SELECT 5::BIGINT AS x FROM range(3)")
parts <- list(dbFetch(res, 2), dbFetch(res), dbFetch(res))
dbClearResult(res)
stopifnot(
  is_like(
    dbReadTable(plain, "t"),
    id = bit64::integer64(),
    price = 1,
    start = base$TIME
  ),
  dbReadTable(plain, "t")$price == 12345678901234568,
  dbReadTable(con, "t")$price == "12345678901234567.89",
  is_like(dbReadTable(con, "t"), id = 1, price = "", start = base$TIME),
  # `ptype` wins, also without rows
  is_like(dbGetQuery(con, none, ptype = ptype), id = "", start = hms::hms()),
  is_like(
    dbReadTable(con, "t", ptype = ptype),
    id = "",
    price = "",
    start = hms::hms()
  ),
  fails(query(con, 1, ptype = list(y = 1L[0])), "exactly one column"),
  fails(query(con, 1, ptype = list(1L[0])), "exactly one column"),
  fails(query(con, "2 AS x, 1", ptype = list(x = "")), "exactly one column"),
  fails(query(con, 1, ptype = list(x = 1)), "does not fit"),
  fails(query(con, 1, ptype = list(x = NULL)), "does not fit"),
  vapply(parts, is_like, NA, x = 1), # Each fetch, the last without rows
  vapply(parts, nrow, 1L) == c(2, 1, 0),
  info$type == c("numeric", "character", "difftime"),
  fails(dbConnect(drv, types = list(NUMBER = 1, MONEY = 1)), "NUMBER, MONEY"),
  # Other queries, and `ptype = NULL` is the same as none
  is_like(
    dbGetQuery(con, "SELECT id, price FROM t;", ptype = NULL),
    id = 1,
    price = ""
  ),
  is_like(dbGetQuery(con, "WITH a AS (FROM t) SELECT id FROM a"), id = 1),
  is_like(dbGetQuery(con, "VALUES (1.5)"), col0 = ""),
  identical(query(con, "? + 1.5", params = list(1L)), "2.5")
)

# Names that duckdb gives, with their defaults, and with entries
values <- c(
  BOOLEAN = "TRUE",
  "CHARACTER VARYING" = "'a'",
  TINYINT = "1::TINYINT",
  INTEGER = "1",
  BIGINT = "count(*)",
  HUGEINT = "sum(1)",
  "DOUBLE PRECISION" = "1.5::DOUBLE",
  REAL = "1.5::REAL",
  DECIMAL = "1.5",
  BLOB = "'a'::BLOB",
  DATE = "DATE '2020-01-01'",
  TIME = "TIME '12:34:56'",
  "TIME WITH TIME ZONE" = "TIMETZ '12:34:56+02'",
  TIMESTAMP = "TIMESTAMP '2020-01-01 12:00:00'",
  "TIMESTAMP WITH TIME ZONE" = "TIMESTAMPTZ '2020-01-01 12:00:00+02'",
  INTERVAL = "INTERVAL 1 MONTH",
  JSON = "'{}'::JSON",
  ENUM = "'a'::ENUM('b', 'a')",
  ROW = "{'x': 1, 'y': [2]}",
  ARRAY = "[{'x': 1}]",
  # Not in the table
  UBIGINT = "18446744073709551615::UBIGINT",
  UINTEGER = "4294967295::UINTEGER",
  MAP = "MAP {'a': 1}",
  UUID = "uuid()",
  "NULL" = "NULL"
)
all <- paste(
  "SELECT",
  paste(values, "AS", dbQuoteIdentifier(plain, names(values)), collapse = ", ")
)
default <- dbGetQuery(plain, all)
expected <- look_up(names(values), list(), duck)
as_text <- lapply(expected, function(x) character())
texts <- dbConnect(drv, types = as_text)
some <- list(
  ROW = tibble::tibble(),
  BLOB = blob::blob(),
  "DECIMAL(16, 0)" = character(),
  DECIMAL = integer(),
  TIME = as.difftime(double(), units = "mins"),
  TIMESTAMP = .POSIXct(double(), "Europe/Zurich"),
  TIMESTAMPTZ = .POSIXct(double(), "Europe/Zurich"),
  HUGEINT = bit64::integer64(),
  ENUM = ordered(character()),
  ARRAY = vctrs::list_of(.ptype = integer())
)
some <- dbConnect(drv, types = some)
times <- as.difftime(c(45296, NA), units = "secs")
midnight <- as.numeric(as.POSIXct("2020-01-01", tz = "UTC"))
enum <- "'a'::ENUM('b', 'a')"
basic <- list(
  TRUE,
  1L,
  1.5,
  "a",
  Sys.Date(),
  Sys.time(),
  times[1],
  list(raw(1))
)
same_class <- function(x) {
  prototype <- dbPrototypes(plain, dbDataType(plain, x))[[1]]
  identical(class(prototype), class(x))
}
stopifnot(
  identical(unname(lapply(default, class)), unname(lapply(expected, class))),
  vapply(dbGetQuery(texts, all), is.character, NA),
  levels(default$ENUM) == c("b", "a"),
  default$UBIGINT == "18446744073709551615",
  vapply(basic, same_class, NA), # For DBItest
  # The text of the database, with the offset that others lose
  default[["TIME WITH TIME ZONE"]] == "12:34:56+02",
  default$INTERVAL == "1 month",
  query(texts, "[1, 2]") == "[1, 2]",
  # Entries match the names that duckdb gives
  inherits(query(some, "{'x': 1}"), "tbl_df"),
  inherits(query(some, "'a'::BLOB"), "blob"),
  query(some, "1.5::DECIMAL(16, 2)") == "1.50",
  identical(query(some, "2.7::DECIMAL(15, 2)"), 3L),
  # Attributes of a prototype
  units(query(some, "TIME '12:30:00'")) == "mins",
  query(some, "TIME '12:30:00'") == 750,
  # `tzone` changes how a time prints, not the instant
  format(query(some, "TIMESTAMP '2020-01-01'"), "%H %Z") == "01 CET",
  as.numeric(query(some, "TIMESTAMP '2020-01-01'")) == midnight,
  format(query(some, "TIMESTAMPTZ '2020-01-01 02:00+02'"), "%H %Z") == "01 CET",
  as.numeric(query(some, "TIMESTAMPTZ '2020-01-01 02:00+02'")) == midnight,
  is.ordered(query(some, enum)),
  levels(query(some, enum)) == c("b", "a"),
  levels(query(some, enum, ptype = list(x = factor(levels = c("a", "z"))))) ==
    c("a", "z"),
  warns(query(some, enum, ptype = list(x = factor(levels = "z")))) ==
    "1 values became `NA`, 0 were rounded",
  identical(query(some, "[1, 2]"), vctrs::list_of(1:2)),
  # Exact, although duckdb gives a double for HUGEINT
  as.character(query(some, "9007199254740993::HUGEINT")) == "9007199254740993",
  warns(query(some, "99999999999999999999::HUGEINT")) ==
    "1 values became `NA`, 0 were rounded",
  # Loss: `NA` out of the range, or the nearest value
  warns(query(con, "1234567890123456789")) ==
    "0 values became `NA`, 1 were rounded",
  quiet(query(con, "1234567890123456789")) == 1234567890123456789,
  warns(query(plain, "3000000000", ptype = list(x = integer()))) ==
    "1 values became `NA`, 0 were rounded",
  is.na(quiet(query(plain, "3000000000", ptype = list(x = integer())))),
  warns(query(con, "5::BIGINT")) == "",
  warns(query(plain, "12345678901234567.89::NUMERIC(38, 2)")) == ""
)

# Arrow through DBI's default method, today and as planned
today <- getMethod("dbSendQueryArrow", "DBIConnection")
planned <- function(conn, statement, params = NULL, ...) {
  if (!is.null(list(...)$ptype)) {
    stop("Arrow results have no `ptype`.")
  }
  res <- dbSendQuery(conn, statement, params = params, ..., use_types = FALSE)
  new("DBIResultArrowDefault", result = res)
}
format_of <- function(send) {
  res <- send(con, "SELECT 1.5 AS x")
  on.exit(dbClearResult(res))
  dbFetchArrow(res)$get_schema()$children$x$format
}
stopifnot(
  format_of(today) == "u", # Text
  format_of(planned) == "g", # Double
  fails(planned(con, "SELECT 1 AS x", ptype = list(x = "")), "no `ptype`")
)

# Matching --------------------------------------------------------------------

# Types of the user and domains, which duckdb does not have, with the rules of
# Postgres. The list stands for its catalog.
pg <- list(defaults = base, aliases = aliases, precision = Inf)
pg$aliases[c("DECIMAL", "DEC", "INT8")] <- c("NUMERIC", "NUMERIC", "BIGINT")
pg$defaults$DECIMAL <- NULL
pg$enums <- list("\"Mood\"" = c("sad", "ok"), COLOR = c("red", "blue"))
pg$composites <- list(PLACE = c(name = "TEXT", x = "NUMERIC(9, 6)"))
pg$composites$ADDRESS <- c(place = "PLACE", tags = "INTEGER[]", c = "color")
pg$domains <- c(PRICE = "NUMERIC(20, 2)")
pg$other <- c("TEXT", "GEOMETRY")

becomes <- function(type, x, types = list()) {
  identical(look_up(type, types, pg)[[1]], x)
}
refuses <- function(types, message = "") {
  fails(look_up(NULL, types, pg), message)
}
named <- function(...) sapply(c(...), function(x) character(), simplify = FALSE)
colors <- factor(levels = c("red", "blue"))
place <- data.frame(name = character(), x = double())
address <- data.frame()
address[c("place", "tags", "c")] <- list(place, list(), colors)
iv <- structure(character(), class = "iv")
long <- list("NUMERIC(16, 0)" = character(), NUMERIC = double())
point <- named("GEOMETRY(Point, 4326)")
point[[1]] <- iv
stopifnot(
  # Case, spaces, aliases, qualifiers, and quotes
  becomes(" int8 ", character(), named("BIGINT")),
  becomes("BigInt", character(), named("INT8")),
  becomes("timestamp(3)  with time zone", base$TIMESTAMP),
  becomes("INTERVAL DAY TO SECOND(6)", iv, list(INTERVAL = iv)),
  becomes('"color"', colors),
  becomes('"Mood"', factor(levels = c("sad", "ok"))),
  # Unknown names are one error
  fails(look_up(c("INT", "NUMBER", "Mood"), list(), pg), "NUMBER, Mood"),
  refuses(named("NUMBER", "MONEY"), "NUMBER, MONEY"),
  refuses(named("NUMERIC(x)"), "NUMERIC(x)"),
  # Domains
  becomes("price", character(), long),
  refuses(named("price"), "price is NUMERIC(20, 2)"),
  # The first entry wins, and a declared precision is a lower bound
  becomes("NUMERIC(15, 2)", double(), long),
  becomes("NUMERIC(38, 9)", character(), long),
  becomes("NUMERIC(10, -10)", double(), long),
  becomes("NUMERIC", character(), long), # Such as max(price), and 1.5
  becomes("DECFLOAT(34)", character(), list("DECFLOAT(16)" = character())),
  # In duckdb, DECIMAL is DECIMAL(18, 3)
  is.character(look_up("DECIMAL", long, duck)[[1]]),
  is.double(look_up("DECIMAL", list("DECIMAL(19, 0)" = character()), duck)[[
    1
  ]]),
  # For other types, only the same parameter matches
  becomes("CHAR(3)", character(), list("CHAR(2)" = iv)),
  becomes("CHAR(2)", iv, list("CHAR(2)" = iv)),
  becomes("GEOMETRY(Point,4326)", iv, point),
  becomes("GEOMETRY(Point,2056)", character(), point),
  refuses(rev(long), "earlier entry"),
  refuses(named("int8", "BIGINT"), "earlier entry"),
  refuses(named("ARRAY", "INTEGER[]"), "earlier entry"),
  # Containers
  becomes("address", address),
  becomes("address[]", list()),
  becomes("address", character(), named("STRUCT")),
  becomes("color", character(), named("ENUM")),
  becomes(
    "color",
    factor(levels = c("red", "blue"), ordered = TRUE),
    list(ENUM = ordered(character()))
  ),
  becomes("INTEGER[]", character(), c(named("INTEGER[]"), list(LIST = list()))),
  becomes("BIGINT[]", list(), c(named("INTEGER[]"), list(LIST = list()))),
  becomes("place", place, list(ROW = data.frame())),
  inherits(look_up("place", list(ROW = tibble::tibble()), pg)[[1]], "tbl_df"),
  # Prototypes that do not fit
  refuses(list(ENUM = integer()), "does not fit"),
  refuses(list(BIGINT = 1), "does not fit"),
  refuses(list(BIGINT = NULL), "does not fit"),
  refuses(list(BIGINT = data.frame()), "does not fit"),
  refuses(list(BIGINT = .Date(double())), "does not fit"),
  refuses(list(DATE = double()), "does not fit"),
  refuses(list(place = place[2:1]), "does not fit"),
  refuses(list(character()), "needs a name"),
  # The entries of the user come first
  names(look_up(NULL, long, pg))[1:2] == names(long),
  names(look_up(NULL, list(), pg)) == names(pg$defaults)
)

# Classes and today's back ends -----------------------------------------------

# The two conversions for numbers: the nearest double, and all digits
keeps_digits <- function(x, digits) {
  identical(as.character(x), digits) &&
    identical(quiet(as.numeric(x)), as.numeric(digits))
}
digits <- c("1234567890123456789", "-5", NA)
big <- bit64::as.integer64(digits)
json <- structure("{}", class = "pq_json") # As RPostgres makes it
# Reading gives the values of the base type, and may lose the class
same <- function(x, y) {
  attributes(x) <- attributes(y) <- NULL
  identical(x, y)
}
reads <- function(x, y) {
  same(x[1], y[1]) && same(x[[1]], y[[1]]) && same(c(x, x), c(y, y))
}
base_names <- c("logical", "integer", "numeric", "character", "list", "Date")
base_names <- c(base_names, "difftime", "POSIXct", "factor", "data.frame")
stopifnot(
  vapply(base, function(x) class(x)[[1]] %in% base_names, NA),
  vapply(base, NROW, 1L) == 0,
  keeps_digits(big, digits),
  !keeps_digits(as.numeric(digits), digits),
  grepl(
    "precision lost",
    tryCatch(as.numeric(big), warning = conditionMessage)
  ),
  unclass(bit64::as.integer64(5)) != 5, # Wrong without its methods
  # Why code should convert before it calculates
  big[[1]] > 5,
  as.numeric(bit64::as.integer64(5) + 1.5) == 6,
  bit64::as.integer64(5) == 5.5,
  reads(hms::hms(5), as.difftime(5, units = "secs")),
  reads(blob::blob(raw(1)), list(raw(1))),
  reads(vctrs::list_of(1), list(1)),
  inherits(hms::hms(5), "difftime"),
  is.list(blob::blob(raw(1))),
  reads(json, "{}"),
  class(c(json, json)) == "character",
  !reads(bit64::as.integer64(5), 5), # Numbers have their own rule
  is.data.frame(tibble::tibble()),
  is.data.frame(tibble::tibble(a = 1)[, 1]), # Unlike a data frame
  # Coercible, as the specification says
  as.character(hms::as_hms(times)) %in% c("12:34:56", NA),
  as.character(hms::as_hms("12:34:56+02")) == "12:34:56"
)

message_of <- function(expr) {
  tryCatch(
    {
      expr
      ""
    },
    warning = conditionMessage
  )
}
bigint <- list(BIGINT = character())
lite <- quiet(connect(RSQLite::SQLite(), types = bigint))
raw <- quiet(connect(duckdb::duckdb(shared_home = FALSE), types = bigint))
invisible(dbExecute(lite, "CREATE TABLE d (day DATE)"))
invisible(dbExecute(lite, "INSERT INTO d VALUES ('2020-01-01'), (18262)"))
one <- "SELECT 3000000000 AS x"
stopifnot(
  # They ignore `types` and `ptype` silently, but DBI could warn
  message_of(dbConnect(RSQLite::SQLite(), types = bigint)) == "",
  grepl("ignores", message_of(connect(RSQLite::SQLite(), types = bigint))),
  message_of(connect(drv, types = bigint)) == "",
  is_like(dbGetQuery(lite, one, ptype = list(x = "")), x = bit64::integer64()),
  is_like(dbGetQuery(raw, one, ptype = list(x = "")), x = 1),
  existsMethod("dbReadTable", c("SQLiteConnection", "character")),
  # SQLite: the values decide, and the declared type only without rows
  is_like(quiet(dbReadTable(lite, "d")), day = ""),
  is_like(dbGetQuery(lite, "SELECT day FROM d WHERE day = 18262"), day = 1L),
  is_like(dbGetQuery(lite, "SELECT day FROM d WHERE day = 1"), day = 1),
  is_like(dbGetQuery(lite, "SELECT 'a' AS x WHERE false"), x = NA)
)
dbDisconnect(lite)
for (x in list(raw, plain, con, texts, some)) {
  dbDisconnect(x, shutdown = TRUE)
}
my <- structure(character(), class = "json")
j <- dbConnect(drv, types = list(JSON = my))
stopifnot(
  dbGetQuery(j, "SELECT ?::INTEGER AS x", params = list(1:3))$x == 1:3,
  dbGetQuery(j, "SELECT 5 AS x -- c")$x == 5,
  fails(dbConnect(drv, types = list("DECIMAL(x)" = "")), "DECIMAL(x)"),
  class(dbGetQuery(j, "SELECT '{}'::JSON AS x")$x) == "json",
  class(dbGetQuery(j, "SELECT '{}'::JSON AS x WHERE false")$x) == "json"
)
dbDisconnect(j, shutdown = TRUE)
cat("\nAll claims hold.\n")
