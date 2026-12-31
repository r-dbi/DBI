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
# defaults, aliases, enums, composites, domains, other,
# and the size that a missing parameter means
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
  size <- column$bound
  if (is.na(column$par)) {
    size <- if (column$name %in% names(db$size)) db$size[[column$name]] else Inf
  }
  isTRUE(size >= entry$bound)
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

is_valid <- function(prototype, type, db) {
  if (is.null(prototype) || NROW(prototype) > 0) {
    return(FALSE)
  }
  fields <- names(db$composites[[type$name]])
  is.character(prototype) ||
    switch(
      kind_of(type, db),
      ROW = is.data.frame(prototype) &&
        (length(prototype) == 0 || identical(names(prototype), fields)),
      ARRAY = is.list(prototype) && !is.data.frame(prototype),
      ENUM = is.factor(prototype),
      !is.data.frame(prototype) && !is.factor(prototype)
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
      Map(is_valid, types, keys, list(db))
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

duck <- list(defaults = base, aliases = aliases)
duck$aliases[c("NUMERIC", "DEC", "INT8")] <- c("DECIMAL", "DECIMAL", "BIGINT")
duck$aliases[["FLOAT"]] <- "REAL"
duck$aliases[["TIMESTAMPTZ"]] <- "TIMESTAMP WITH TIME ZONE"
duck$defaults[c("NUMERIC", "FLOAT")] <- NULL
duck$defaults$BIGINT <- bit64::integer64() # A class of the back end
duck$other <- c("UUID", "HUGEINT")
duck$size <- c(DECIMAL = 18)

invisible(setGeneric("dbPrototypes", function(conn, type = NULL, ...) {
  standardGeneric("dbPrototypes")
}))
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

setMethod("dbConnect", "TypedDriver", function(drv, ..., types = list()) {
  look_up(NULL, types, duck) # Fails before connecting
  drv <- duckdb::duckdb(shared_home = FALSE)
  con <- dbConnect(drv, ..., bigint = "integer64")
  new("TypedConnection", con, types = types)
})

setMethod("dbPrototypes", "TypedConnection", function(conn, type = NULL, ...) {
  look_up(type, conn@types, duck)
})

# The database converts to text, so that no digit is lost
setMethod(
  "dbSendQuery",
  c("TypedConnection", "character"),
  function(conn, statement, ..., ptype = list()) {
    raw <- as(conn, "duckdb_connection")
    if (!grepl("^\\s*SELECT", statement)) {
      return(dbSendQuery(raw, statement, ...))
    }
    columns <- dbGetQuery(raw, paste("DESCRIBE", statement))
    at <- lapply(names(ptype), function(x) which(columns$column_name == x))
    stopifnot("Each name must match exactly one column" = lengths(at) == 1)
    prototypes <- dbPrototypes(conn, columns$column_type)
    prototypes[unlist(at)] <- ptype
    value <- paste0("#", seq_along(prototypes))
    text <- vapply(prototypes, is.character, NA)
    value[text] <- paste0("CAST(", value[text], " AS VARCHAR)")
    value <- paste(value, "AS", dbQuoteIdentifier(raw, columns$column_name))
    value <- paste(value, collapse = ", ")
    res <- dbSendQuery(raw, paste0("SELECT ", value, " FROM (", statement, ")"))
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

# Only the conversions that the checks need
convert <- function(x, to) {
  if (identical(class(x), class(to))) {
    return(x)
  }
  out <- suppressWarnings(switch(
    class(to)[[1]],
    integer = as.integer(x),
    numeric = as.numeric(x),
    hms = hms::as_hms(x),
    stop("No conversion to ", class(to)[[1]], call. = FALSE)
  ))
  if (inherits(x, "integer64")) {
    back <- suppressWarnings(bit64::as.integer64(out))
    lost <- sum(!is.na(x) & !(back == x) %in% TRUE)
    text <- if (is.integer(out)) "became `NA`" else "were rounded"
    if (lost > 0) {
      warning(warningCondition(
        paste(lost, "integers", text),
        class = "dbi_warning_lossy"
      ))
    }
  }
  out
}

# The examples ----------------------------------------------------------------

fails <- function(expr, message = "") {
  out <- try(expr, silent = TRUE)
  inherits(out, "try-error") && grepl(message, out, fixed = TRUE)
}
warns <- function(expr) {
  tryCatch(is.null(expr), dbi_warning_lossy = function(e) TRUE)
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
digits <- "12345678901234567.89"
none <- "SELECT id, start FROM t WHERE false"
res <- dbSendQuery(con, "SELECT id, price, start FROM t")
info <- dbColumnInfo(res)
dbClearResult(res)
res <- dbSendQuery(con, "SELECT 5::BIGINT AS x FROM range(3)")
parts <- list(dbFetch(res, 2), dbFetch(res), dbFetch(res))
dbClearResult(res)
big <- "SELECT 1234567890123456789 AS x"
time <- "SELECT TIMETZ '12:34:56+02' AS x"
dec <- "SELECT 12345678901234567.89::NUMERIC(38, 2) AS x"
stopifnot(
  is_like(
    dbReadTable(plain, "t"),
    id = bit64::integer64(),
    price = 1,
    start = base$TIME
  ),
  as.character(dbReadTable(plain, "t")$price) != digits,
  dbReadTable(con, "t")$price == digits,
  is_like(dbReadTable(con, "t"), id = 1, price = "", start = base$TIME),
  # `ptype` wins, also without rows
  is_like(dbGetQuery(con, none, ptype = ptype), id = "", start = hms::hms()),
  is_like(
    dbReadTable(con, "t", ptype = ptype),
    id = "",
    price = "",
    start = hms::hms()
  ),
  fails(dbGetQuery(con, none, ptype = list(x = 1L)), "exactly one column"),
  fails(dbGetQuery(con, "SELECT 1 a, 2 a", ptype = list(a = character()))),
  vapply(parts, is_like, NA, x = 1), # Each fetch, the last without rows
  vapply(parts, nrow, 1L) == c(2, 1, 0),
  info$type == c("numeric", "character", "difftime"),
  # Loss
  warns(dbGetQuery(con, big)),
  identical(quiet(dbGetQuery(con, big))$x, 1234567890123456789),
  warns(dbGetQuery(plain, big, ptype = list(x = integer()))),
  is.na(quiet(dbGetQuery(plain, big, ptype = list(x = integer())))$x),
  !warns(dbGetQuery(con, "SELECT 5::BIGINT AS x")),
  !warns(dbGetQuery(plain, dec)),
  dbGetQuery(plain, time)$x == "12:34:56+02",
  # Arrow has the types of the database
  grepl("^d:38,2", dbGetQueryArrow(con, dec)$get_schema()$children$x$format),
  # Who knows `types`
  hasMethod("dbPrototypes", class(con)),
  !hasMethod("dbPrototypes", "duckdb_connection"),
  fails(dbConnect(drv, types = list(NUMBER = 1, MONEY = 1)), "NUMBER, MONEY")
)

# Matching --------------------------------------------------------------------

# A database with types of the user, and without limit for NUMERIC
pg <- list(defaults = base, aliases = aliases)
pg$aliases[c("DECIMAL", "DEC", "INT8")] <- c("NUMERIC", "NUMERIC", "BIGINT")
pg$defaults$DECIMAL <- NULL
pg$enums <- list("\"Mood\"" = c("sad", "ok"), COLOR = c("red", "blue"))
pg$composites <- list(PLACE = c(name = "TEXT", x = "NUMERIC(9, 6)"))
pg$composites$ADDRESS <- c(place = "PLACE", tags = "INTEGER[]", c = "color")
pg$domains <- c(PRICE = "NUMERIC(20, 2)")
pg$other <- c("TEXT", "GEOMETRY")
pg$size <- c(CHARACTER = 1)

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
long <- list("NUMERIC(16, 0)" = character(), NUMERIC = double())
point <- named("GEOMETRY(Point, 4326)")
point[[1]] <- list()
stopifnot(
  # Case, spaces, aliases, qualifiers, and quotes
  becomes(" int8 ", character(), named("BIGINT")),
  becomes("BigInt", character(), named("INT8")),
  becomes("timestamp(3)  with time zone", base$TIMESTAMP),
  becomes("INTERVAL DAY TO SECOND(6)", double(), list(INTERVAL = double())),
  becomes('"color"', colors),
  becomes('"Mood"', factor(levels = c("sad", "ok"))),
  # Unknown names are one error
  fails(look_up(c("INT", "NUMBER", "Mood"), list(), pg), "NUMBER, Mood"),
  refuses(named("NUMBER", "MONEY"), "NUMBER, MONEY"),
  refuses(named("NUMERIC(x)"), "NUMERIC(x)"),
  # Domains
  becomes("price", character(), long),
  refuses(named("price"), "price is NUMERIC(20, 2)"),
  # The first entry wins, and an integer parameter is a lower bound
  becomes("NUMERIC(15, 2)", double(), long),
  becomes("NUMERIC(38, 9)", character(), long),
  becomes("NUMERIC", character(), long),
  becomes("CHAR", character(), list("CHAR(2)" = double())),
  becomes("GEOMETRY(Point,4326)", list(), point),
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
  refuses(list(place = place[2:1]), "does not fit"),
  refuses(list(character()), "needs a name"),
  # The entries of the user come first
  names(look_up(NULL, long, pg))[1:2] == names(long),
  names(look_up(NULL, list(), pg)) == names(pg$defaults)
)

# The base types and the specification ----------------------------------------

# as.numeric() gives the nearest double, as.character() all digits
keeps_digits <- function(x, digits) {
  identical(as.character(x), digits) &&
    identical(quiet(as.numeric(x)), as.numeric(digits))
}
digits <- c("1234567890123456789", "-5", NA)
seconds <- as.difftime(c(45296, NA), units = "secs")
base_names <- c("logical", "integer", "numeric", "character", "list", "Date")
base_names <- c(base_names, "difftime", "POSIXct", "factor", "data.frame")
warned <- tryCatch(as.numeric(bit64::as.integer64(digits)), warning = is.list)
sqlite <- dbConnect(RSQLite::SQLite(), types = list(BIGINT = character()))
raw <- dbConnect(
  duckdb::duckdb(shared_home = FALSE),
  types = list(BIGINT = character())
)
old <- dbGetQuery(sqlite, "SELECT 1234567890123456789 AS a, x'01' AS b")
stopifnot(
  vapply(base, function(x) class(x)[[1]] %in% base_names, NA),
  vapply(base, NROW, 1L) == 0,
  keeps_digits(bit64::as.integer64(digits), digits),
  keeps_digits(digits, digits),
  !keeps_digits(as.numeric(digits), digits),
  warned, # integer64 warns about the loss
  unclass(bit64::as.integer64(5)) != 5, # Wrong without its methods
  # Coercible, as the specification says
  as.character(hms::as_hms(seconds)) %in% c("12:34:56", NA),
  as.character(hms::as_hms("12:34:56+02")) == "12:34:56",
  # Code for base types works with the classes
  as.numeric(hms::hms(45296), units = "secs") == 45296,
  inherits(hms::hms(1), "difftime"),
  is.raw(blob::blob(raw(1))[[1]]),
  is.null(blob::blob(NULL)[[1]]),
  is.list(vctrs::list_of(1)),
  is.data.frame(tibble::tibble()),
  # Back ends ignore `types` and `ptype` today
  is_like(old, a = bit64::integer64(), b = blob::blob()),
  is_like(dbGetQuery(raw, big, ptype = list(x = "")), x = 1)
)
dbDisconnect(sqlite)
for (x in list(raw, plain, con)) {
  dbDisconnect(x, shutdown = TRUE)
}
cat("\nAll claims hold.\n")
