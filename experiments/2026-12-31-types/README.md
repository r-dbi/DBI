# Choosing R types for database types

A proposal: users choose the R types that database types become, in the same way for all back ends.
DBI names a base R type for each database type.
A back end may return a class of its own where the base type loses something, and says so.

**No back end has implemented this yet.**
[`prototype.R`](prototype.R) has the matching of names in base R, and a subclass of duckdb that runs the examples below.
It ran with R 4.5.3 on Linux: `Rscript experiments/2026-12-31-types/prototype.R`.

## What a user writes

A choice is a prototype, an R vector of length zero.
`types` names database types for a connection, and `ptype` names columns for a query, and wins.

```r
con <- dbConnect(drv, types = list(NUMERIC = character(), BIGINT = double()))
dbReadTable(con, "t")
#>   id                price      start
#> 1  7 12345678901234567.89 45296 secs
dbGetQuery(con, "SELECT id, start FROM t", ptype = list(id = character(), start = hms::hms()))
#>   id    start
#> 1  7 12:34:56
```

`dbSendQuery()`, `dbGetQuery()` and `dbReadTable()` take `ptype`.
Each name must match exactly one column.
Without `types`, the price above is `12345678901234568`.
A choice holds for every fetch, even without rows, and `dbColumnInfo()` reports its first class in `type`.

## `dbPrototypes(conn, type = NULL, ...)`

This new generic returns a named list: the prototypes of the user, then the other defaults.
With names, it returns their prototypes:

```r
str(dbPrototypes(con, c("int8", "Numeric(38, 2)")))
#> List of 2
#>  $ int8          : num(0) 
#>  $ Numeric(38, 2): chr(0) 
```

Names unknown to the database are one error that lists them all, also in `dbConnect()`.
Other types, such as from extensions, are `character()`.
DBI has no default method, so `hasMethod("dbPrototypes", class(con))` tells who knows `types`.

## Defaults

A back end offers the types below that its database has, and its own.

| Database types | Base R prototype | What it loses | What back ends return instead today |
|---|---|---|---|
| `BOOLEAN` | `logical()` | nothing | `integer` in RSQLite and RMariaDB |
| `SMALLINT`, `INTEGER` | `integer()` | -2^31, which is `NA` in R | |
| `BIGINT` | `double()`, see below | digits beyond 2^53 | `bit64::integer64`, `integer` in bigrquery |
| `NUMERIC`, `DECIMAL`, `DECFLOAT` | `double()` | digits beyond the 15th | |
| `REAL`, `FLOAT`, `DOUBLE PRECISION` | `double()` | nothing | |
| `CHARACTER`, `CHARACTER VARYING`, `CHARACTER LARGE OBJECT` | `character()` | nothing | |
| `BINARY`, `BINARY VARYING`, `BINARY LARGE OBJECT` | `list()` of raw vectors | nothing | `blob::blob`, but not in duckdb |
| `DATE` | `.Date(double())` | nothing | `character` in RSQLite |
| `TIME` | `as.difftime(double(), units = "secs")` | printing as `12:34:56` | `hms::hms`, but not in duckdb |
| `TIME WITH TIME ZONE` | `character()` | nothing | `hms::hms` or `difftime`, without the offset |
| `TIMESTAMP`, `TIMESTAMP WITH TIME ZONE` | `.POSIXct(double())` | digits beyond microseconds | `character` in RSQLite |
| `INTERVAL` | `character()` | nothing | `difftime` in duckdb, with 30 days for a month |
| `JSON`, `XML` | `character()` | nothing | text of class `pq_json` in RPostgres |
| `ENUM` | `factor()` | nothing | text in RPostgres and RMariaDB |
| `ROW` | `data.frame()` | `NULL` rows, which become rows of `NA` | text in RPostgres |
| `ARRAY` | `list()` | the element type, if all are empty | text in RPostgres |

Today's types are from RSQLite 3.54.1, RPostgres 1.5.0, RMariaDB 1.4.0, duckdb 2.0.1, odbc 1.7.2 and bigrquery 1.6.3.
RSQLite returns `Date`, `POSIXct` and `hms::hms` with `extended_types = TRUE`.

**Numbers with many digits are rounded by default**, unless the back end has a class for them.
Who needs all digits writes `types = list(NUMERIC = character())`, which works with every back end that knows `types`.

**`BIGINT` needs a class.**
DBI's specification asks for a container for all 64-bit values, and base R has no such number.
So users can ask for `double()` everywhere, but a back end that has it as the default does not meet the specification.
duckdb is one today, and skips the tests for this.

## Classes of back ends

A back end may return its own class by default where the base type loses something.
Code for several back ends can rely on this:

- For numbers, `as.numeric()` gives the nearest double, and `as.character()` all digits, as a decimal number.
  For 64-bit integers, `as.numeric()` warns if it rounds, as the specification says.
- For other types, the class behaves like the base type.
  Blobs and arrays are lists, `ROW` is a data frame, and times are `difftime`.
- `[`, `[[` and `c()` work. A `NULL` of the database is `NA`, or `NULL` in a list.
- `dbBind()`, `dbQuoteLiteral()` and `dbAppendTable()` write all digits back, and `dbDataType()` returns a type that holds them.
- The back end loads the package with the methods. Without them, an `integer64` is a wrong number.
- `dbPrototypes()` shows the class, and the user can still choose the base type or `character()`.

`integer64`, `blob`, `hms`, tibbles and `vctrs::list_of()` fit.
DBI imports none of them.

## Matching

- Types ignore case, extra spaces and qualifiers of `INTERVAL`.
  Short forms such as `INT` and `VARCHAR` are aliases, and a back end adds its own, such as `int8`.
- Quotes work as in the database. In Postgres, `"color"` is `color`, but `"Mood"` keeps case and quotes.
- The first entry that matches wins, and one without parameters matches every column of its type.
- An integer parameter is a lower bound, and a scale is ignored: `NUMERIC(16, 0)` means 16 digits or more.
  Others match exactly, as in `GEOMETRY(Point, 4326)`.
  The database decides what a missing parameter means: in Postgres, `NUMERIC` has no limit.
- `ROW`, or `STRUCT`, stands for all composite types, `ARRAY`, or `LIST`, for all arrays, and `ENUM` for all enums.
  An entry for one type, such as `INTEGER[]`, goes before these.
- What `data.frame()` and `factor()` leave open comes from the database: columns, and labels in order.
  Elements of a `list()` follow the entry for their type.
- A domain counts as its base type, and an entry for it is an error that names the base type.

`dbConnect()` also refuses entries that are unnamed or covered by an earlier one.
It refuses prototypes with elements, or that do not fit, such as `integer()` for an enum.

## Values

- Integers that overflow and enum values outside the levels become `NA`.
  A `BIGINT` that `double()` rounds keeps the rounded value. All warn with class `dbi_warning_lossy`.
- Rounding a `NUMERIC` does not warn, because most decimal fractions are not exact in a double.
- An existing argument such as `bigint` sets the default, and an entry in `types` wins.
- Arrow results are not affected: they have the types of the database.

## Back ends that do not know `types`

RSQLite, duckdb and RPostgres ignore it silently: they connect and return their usual types.
odbc puts it into the connection string.
So the generic `dbConnect()` should warn if it gets `types` and the connection has no method for `dbPrototypes()`.

## What DBI has to do

- Add the generic, and document `types`, `ptype`, the table and the rule for classes.
- Hand `ptype` on in the default method of `dbReadTable()`, which drops it today. `dbGetQuery()` hands it on already.
- Offer helpers for names, so that all back ends match alike. Part 1 of `prototype.R` has them, in base R.
- Test in DBItest: `dbPrototypes(con, dbDataType(con, x))` for basic R values, results with and without rows, and the rule for classes.
- Change the specification of results in three places:
  - Column types "depend on the data returned". They should depend on the type of the column, where the database has one.
    SQLite has none for expressions.
  - The test for `1.5` wants a plain double. In Postgres, `1.5` is a `NUMERIC`, for which a back end may have a class.
  - The rules for 64-bit integers should hold only if the user has not chosen another type.

A back end adds the argument, a method for `dbPrototypes()`, its aliases and the conversions.
It has to convert before digits are lost, so DBI cannot do this on top of `dbFetch()`.

## Related work

- [#201](https://github.com/r-dbi/DBI/issues/201) asked for a choice of types per connection or query.
- [#794](https://github.com/r-dbi/DBI/pull/794) keeps the connection in each result, so any result leads to `dbPrototypes()`.
  The proposal does not depend on it.
- [#800](https://github.com/r-dbi/DBI/pull/800) lets DBI remember its own arguments of `dbConnect()`.
  `types` is not one of them, because the back end needs it. But the same code could give the warning above.
- [#815](https://github.com/r-dbi/DBI/issues/815) chooses the class of the whole result, also with a prototype.
  DBI can do that after the fetch, since no value changes. `types` only covers data frames inside of a result, as `ROW`.
- [#393](https://github.com/r-dbi/DBI/issues/393) asks for the SQL type of a column, which tells users the name to write.

## Limits

- DBI's default for `dbSendQueryArrow()` builds Arrow data from `dbFetch()`.
  So back ends without Arrow methods of their own, such as RSQLite, have to turn `types` off there.
- Base R cannot say that a list has elements of one type. `vctrs::list_of()` can, if the back end supports it.
- `dbBind()` and `dbAppendTable()` warn about factors, also those from an enum.
- The prototype does not cover elements of arrays, enum values outside of the levels, time zones, or writing.

## Open questions

- May a back end return `BIGINT` as `double()` by default?
  Recommended: no, as the specification says today. Rounded keys are wrong, and a warning is easy to miss.
- May existing back ends keep defaults that lose more than the table, such as a `TIME WITH TIME ZONE` without its offset?
  Recommended: yes, until their next major version, if `dbPrototypes()` shows them.
- Where do the helpers for names live?
  Recommended: in DBI, exported for back ends. Copies would soon differ.
- Should DBI warn or fail if a back end does not know `types`?
  Recommended: warn, since the connection is open by then and works.
- How do users find the SQL type of a column?
  Recommended: an optional column `.sql_type` in `dbColumnInfo()`, with names that `dbPrototypes()` knows, as a separate change.
- How are arrays and composite values written?
  Today, DBI and RSQLite refuse them: list columns have to hold raw vectors.
  And `dbDataType()` of a data frame returns a type for each of its columns, so there is no way to ask for that of a `ROW` column.
  Recommended: a list column is an array if the back end supports it, and a list of raw vectors stays a blob.
  Creating a table with a data frame column needs its type from the user, as in `field.types`. Appending does not.
- Should data frames for `ROW` be tibbles if the result is one, as with bigrquery or #815?
  Recommended: yes, unless `types` has an entry for `ROW`.
