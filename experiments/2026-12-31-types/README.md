# Choosing R types for database types

A proposal: users choose the R types that database types become, in the same way for all back ends.
DBI names a base R type for each, and back ends may return certain classes instead.

**No back end has implemented this yet.**
[`prototype.R`](prototype.R) has the matching of names in base R, and a subclass of duckdb that runs the examples.

## What a user writes

A choice is a prototype, an R vector of length zero.
`types` names database types for a connection.
`ptype` names columns for a query, and wins.

```r
con <- dbConnect(drv, types = list(NUMERIC = character(), BIGINT = double()))
dbReadTable(con, "t")
#>   id                price      start
#> 1  7 12345678901234567.89 45296 secs
dbGetQuery(con, "SELECT id, start FROM t", ptype = list(id = character(), start = hms::hms()))
#>   id    start
#> 1  7 12:34:56
```

Without `types`, the price is `12345678901234568`.
`dbSendQuery()`, `dbGetQuery()` and `dbReadTable()` take `ptype`.
Each name must match exactly one column, and each prototype must fit.
A choice holds for every fetch, also without rows.
A clone, `dbConnect(con)`, keeps `types` unless it gets its own.

## `dbPrototypes(conn, type = NULL, ...)`

This new generic returns a named list: the entries of the user, then the other defaults.
With names, it returns their prototypes:

```r
str(dbPrototypes(con, c("int8", "Numeric(38, 2)")))
#> List of 2
#>  $ int8          : num(0) 
#>  $ Numeric(38, 2): chr(0) 
```

Names can be copied from the database with their parameters, which matter only where the back end allows them in entries.
One error lists all unknown names, also in `dbConnect()`.
Known types that nobody lists are `character()`.
DBI has no default method, so `hasMethod("dbPrototypes", class(con))` tells who knows `types`.

## Defaults

A back end offers the types below that its database has, and its own.
The last column is complete.

| Database types | Base R prototype | What it loses | A back end may return |
|---|---|---|---|
| `BOOLEAN` | `logical()` | nothing | |
| `SMALLINT`, `INTEGER` | `integer()` | -2^31, which is `NA` in R | |
| `BIGINT` | `double()`, **only on request** | digits beyond 2^53 | **must return** a class for all values, today `bit64::integer64` |
| `NUMERIC`, `DECIMAL`, `DECFLOAT` | `double()` | digits beyond the 15th | a class for numbers |
| `REAL`, `FLOAT`, `DOUBLE PRECISION` | `double()` | nothing | |
| `CHARACTER`, `CHARACTER VARYING`, `CHARACTER LARGE OBJECT` | `character()` | nothing | |
| `BINARY`, `BINARY VARYING`, `BINARY LARGE OBJECT` | `list()` of raw vectors | nothing | `blob::blob` |
| `DATE` | `.Date(double())` | nothing | |
| `TIME` | `as.difftime(double(), units = "secs")` | printing as `12:34:56` | `hms::hms` |
| `TIME WITH TIME ZONE` | `character()` | nothing | |
| `TIMESTAMP`, `TIMESTAMP WITH TIME ZONE` | `.POSIXct(double())` | digits beyond microseconds | |
| `INTERVAL`, `JSON`, `XML` | `character()` | nothing | text with a class |
| `ENUM` | `factor()` | nothing | |
| `ROW` | `data.frame()` | `NULL` rows, which become rows of `NA` | a tibble |
| `ARRAY` | `list()` | the element type of a column without values | `vctrs::list_of()` |

**`BIGINT` is the exception.**
DBI's specification asks for all 64-bit values, and no base R type for numbers holds them.
The defaults of duckdb (`double`) and bigrquery (`integer`) do not meet it.

**Other long numbers are rounded by default**, unless the back end has a class for them.
Who needs all digits writes `types = list(NUMERIC = character())`.

Existing back ends may keep defaults that lose more than the table until their next major version.

## Classes of back ends

DBI imports none of these packages, but a class has to follow rules:

- It keeps the base type: `is.character()`, `is.list()`, `is.data.frame()` or `inherits(x, "difftime")` is still true.
- A class for numbers has two conversions instead: `as.numeric()` gives the nearest double, and `as.character()` all digits.
  Code for several back ends calls one of them first: with `integer64`, `5 + 1.5` is 6, and `5 == 5.5` is `TRUE`.
- For other classes, `[`, `[[` and `c()` give the values that the base type gives, except for `x[, 1]` of a tibble.
  The class may get lost, as for text of class `pq_json` in RPostgres.
- The back end writes all digits back, and loads the package with the methods.

## Matching

- Types ignore case, extra spaces, and qualifiers and precision of `INTERVAL`, and quotes work as in the database.
  `VARCHAR` and other short forms are aliases, and a back end adds its own, such as `int8`.
- Entries have no parameters: `NUMERIC` matches every `NUMERIC` column, such as `NUMERIC(38, 2)`.
  A back end may allow names such as `NUMERIC(16, 0)`, and then documents which columns they match.
  Otherwise, they are an error that names the type without parameters.
  Names with a schema are unknown for now, also in `dbPrototypes()`.
- `ROW`, or `STRUCT`, stands for all composite types, `ARRAY`, or `LIST`, for all arrays, and `ENUM` for all enums.
  The first entry that matches wins, so `INTEGER[]` goes before `ARRAY`.
- Columns of a `data.frame()` and labels of a `factor()` without levels come from the database.
  Elements of a `list()` follow the entry for their type.
- A domain counts as its base type, and an entry for it is an error that names the base type.
- A type created after connecting is looked up when a result first has it.

`dbConnect()` also refuses entries without a name, covered by an earlier one, or with a prototype that does not fit.

## Values

- A value outside the range or the levels of the prototype becomes `NA` with a warning of class `dbi_warning_lossy`.
  One that is not exact becomes the nearest value, with ties as the back end rounds.
  `character()` is the text of the database.
- Rounding warns only for `BIGINT`, since most decimals are inexact anyway.
- `character()` fits every type, numbers fit numbers, and a prototype with the class of the default fits its type.
  A back end may allow more.
- The class of a prototype and `units` are kept.
  `tzone` changes how a time prints, not the instant.
  A `TIMESTAMP` without time zone is read as UTC, or as an argument such as `timezone` says.
- `types = list(BIGINT = ...)` replaces the argument `bigint`, which is to leave the specification
  ([DBItest#631](https://github.com/r-dbi/DBItest/pull/631)).
  Back ends may keep it as a short form.
- Arrow results ignore `types`, and `ptype` is an error there.

**SQLite** stores a type with each value, so the table applies to no column.
Without an entry, the values decide, as today.
Without rows, the declared type decides, and an expression is `logical`.
Entries match the declared type, so no name is unknown, and only `ptype` can choose for an expression.
`dbPrototypes(con)` returns only the entries of the user, and `NULL`, not `character()`, for names without one, such as `"DATE"`.
DBItest accepts that.

## Back ends today

- RSQLite and duckdb ignore `types` and `ptype` silently.
  So does RPostgres, but `types = list(BIGINT = 1)` fails with "invalid connection option".
  odbc puts `types` into the connection string.
- RSQLite and RMariaDB return `integer` for `BOOLEAN`, and RSQLite the stored text or number for dates and times.
- RPostgres and duckdb drop the offset of `TIME WITH TIME ZONE`.
  In duckdb, `INTERVAL` is a `difftime`, and a month 30 days.
- RPostgres returns text for enums, arrays and composite types, and RMariaDB for enums.

Checked with R 4.5.3, RSQLite 3.54.1, RPostgres 1.5.0, RMariaDB 1.4.0, duckdb 2.0.1, odbc 1.7.2 and bigrquery 1.6.3.

## What has to change

A back end adds `types`, `ptype`, a method for `dbPrototypes()`, its aliases and the conversions.
Digits are lost before `dbFetch()` returns, so DBI cannot do this.
DBI has to:

- Add the generic, and warn about `types` and `ptype` if a back end has no method for it.
- Export the helpers for names, part 1 of `prototype.R`, for back ends whose entries have no parameters.
- Hand `ptype` on in `dbReadTable()`, as `dbGetQuery()` does.
  RSQLite, RPostgres, RMariaDB and bigrquery have their own methods.
- Let the default method of `dbSendQueryArrow()` call `dbSendQuery(use_types = FALSE)`, a new argument for this.
  Otherwise, `types` would reach Arrow.
- Relax the specification: column types "depend on the data returned", the test for `1.5` wants a plain double,
  and the rules for 64-bit integers do not know a choice of the user.
- Document an optional column `.sql_type` in `dbColumnInfo()`, so that users know which name to write
  ([#393](https://github.com/r-dbi/DBI/issues/393)).
- Test in DBItest `dbPrototypes(con, dbDataType(con, x))`, results without rows, and the rules for classes.

## Related work

- [#201](https://github.com/r-dbi/DBI/issues/201) asked for this, and was closed for #203,
  now [dbi3#22](https://github.com/r-dbi/dbi3/issues/22), which is open.
  The deprecated `dbSetDataMappings()` was an earlier try.
- [#794](https://github.com/r-dbi/DBI/pull/794) keeps the connection in each result, and with it `dbPrototypes()`.
- [#800](https://github.com/r-dbi/DBI/pull/800) lets DBI remember its own arguments of `dbConnect()`.
  The same code could give the warning.
- [#815](https://github.com/r-dbi/DBI/issues/815) chooses the class of the whole result, `ROW` only that of data frames inside.
- [#817](https://github.com/r-dbi/DBI/issues/817) is the plan for nested columns, including writing.

**Not covered by the prototype:** SQLite, elements of arrays and fields of composite types, arrays of fixed size,
arrays in DBI's Arrow method, types created after connecting, clones, `.sql_type`, a later `dbBind()`,
`INSERT ... RETURNING`, several statements in one call, writing, a warning about `ptype`,
and one for the smallest `INTEGER` and `BIGINT`, which are `NA` in R.
Rules for Postgres run against a list written by hand, those for duckdb with its own names.
