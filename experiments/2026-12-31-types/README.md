# Choosing R types for database types

A proposal: users choose the R types that database types become, in the same way for all back ends.
DBI names a base R type for each database type, and a back end may return certain classes instead.

**No back end has implemented this yet.**
[`prototype.R`](prototype.R) has the matching of names in base R, and a subclass of duckdb that runs the examples below.
It ran with R 4.5.3 on Linux: `Rscript experiments/2026-12-31-types/prototype.R`.

## What a user writes

A choice is a prototype, an R vector of length zero.
`types` names database types for a connection. `ptype` names columns for a query, and wins.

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

`dbSendQuery()`, `dbGetQuery()` and `dbReadTable()` take `ptype`, and each name must match exactly one column.
A choice holds for every fetch, even without rows.

## `dbPrototypes(conn, type = NULL, ...)`

This new generic returns a named list: the entries of the user, then the other defaults.
With names, it returns their prototypes:

```r
str(dbPrototypes(con, c("int8", "Numeric(38, 2)")))
#> List of 2
#>  $ int8          : num(0) 
#>  $ Numeric(38, 2): chr(0) 
```

Names unknown to the database are one error that lists them all, also in `dbConnect()`.
Types that DBI and the back end do not cover are `character()`.
DBI has no default method, so `hasMethod("dbPrototypes", class(con))` tells who knows `types`.

## Defaults

A back end offers the types below that its database has, and its own.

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
DBI's specification asks for a container for all 64-bit values, and base R has none that calculates.
The defaults of duckdb (`double`) and bigrquery (`integer`) do not meet it.

**Other numbers with many digits are rounded by default**, unless the back end has a class for them.
Who needs all digits writes `types = list(NUMERIC = character())`.

## Classes of back ends

DBI imports none of these packages. A class has to follow these rules:

- It keeps the base type: `is.character()`, `is.list()`, `is.data.frame()` or `inherits(x, "difftime")` is still true.
- A class for numbers has two conversions instead: `as.numeric()` gives the nearest double, and `as.character()` all digits.
  Comparison and arithmetic work, but the class decides the result: `5 + 1.5` is 6 for an `integer64`.
  So code for several back ends calls `as.numeric()` first.
- Reading works as for the base type: `[`, `[[`, and `c()` of vectors of the class. Only `x[, 1]` of a tibble differs.
- The back end writes all digits back, and loads the package with the methods.

## Matching

- Types ignore case, extra spaces and qualifiers of `INTERVAL`, and quotes work as in the database.
  Short forms such as `VARCHAR` are aliases, and a back end adds its own, such as `int8`.
- The first entry that matches wins, and one without parameters matches every column of its type.
- `NUMERIC(16, 0)` means columns declared with 16 digits or more, whatever their scale. The same holds for `DECIMAL`.
  Columns without a declared precision, such as `sum()` over `BIGINT` in Postgres, only match `NUMERIC`.
  For other types, parameters match exactly, as in `CHAR(2)`.
- `ROW`, or `STRUCT`, stands for all composite types, `ARRAY`, or `LIST`, for all arrays, and `ENUM` for all enums.
  An entry for one type, such as `INTEGER[]`, goes before these.
- Columns of a `data.frame()` and labels of a `factor()` come from the database. Elements of a `list()` follow the entry for their type.
- A domain counts as its base type, and an entry for it is an error that names the base type.

`dbConnect()` also refuses entries without a name, covered by an earlier one, or with a prototype that does not fit.

## Values

- A value outside the range of the prototype becomes `NA` with a warning. One that is not exact becomes the nearest value.
  `character()` is the text of the database.
- Rounding warns only for `BIGINT`, since most decimal fractions are not exact anyway. The class is `dbi_warning_lossy`.
- `character()` fits every type, numbers fit numbers, and the prototype from the table fits its type. A back end may allow more.
- Attributes of a prototype are kept, such as `tzone` and `units`.
- `types = list(BIGINT = ...)` replaces the argument `bigint`, which leaves the specification
  ([DBItest#606](https://github.com/r-dbi/DBItest/issues/606)). Back ends may keep it as a short form.
- Arrow results ignore `types` and `ptype`.

**SQLite** stores a type with each value, and any name can be the declared type of a column, so no name is unknown.
Entries match the declared type. An expression has none, so only `ptype` can choose for it.
Without a choice, RSQLite looks at the values, and expressions without rows are `logical`.

## Back ends today

- RSQLite and duckdb ignore `types` and `ptype` silently. So does RPostgres,
  except that `types = list(BIGINT = 1)` fails with "invalid connection option".
  odbc puts `types` into the connection string.
- RSQLite and RMariaDB return `integer` for `BOOLEAN`, and RSQLite the stored text or number for dates and times.
- RPostgres and duckdb drop the offset of `TIME WITH TIME ZONE`. In duckdb, `INTERVAL` is a `difftime`, with 30 days for a month.
- RPostgres returns text for enums, arrays and composite types, and RMariaDB for enums.

Read or run with RSQLite 3.54.1, RPostgres 1.5.0, RMariaDB 1.4.0, duckdb 2.0.1, odbc 1.7.2 and bigrquery 1.6.3.

## What has to change

A back end adds `types`, `ptype`, a method for `dbPrototypes()`, its aliases and the conversions.
DBI cannot do this for it, because digits are lost before `dbFetch()` returns.

In DBI and DBItest:

- Add the generic, and let `dbConnect()` warn if it gets `types` and there is no method for `dbPrototypes()`.
- Offer the helpers for names, part 1 of `prototype.R`, so that all back ends match alike.
- Hand `ptype` on in `dbReadTable()`, as `dbGetQuery()` does. RSQLite, RPostgres and RMariaDB have methods of their own.
- Let the default method of `dbSendQueryArrow()` call `dbSendQuery(ptype = NULL)`, which means: without `types`.
  It goes through data frames, so `types` would reach Arrow results.
- Relax the specification: column types "depend on the data returned", the test for `1.5` wants a plain double,
  and the rules for 64-bit integers do not know a choice of the user.
- Test `dbPrototypes(con, dbDataType(con, x))`, results without rows, and the rules for classes.

## Related work

- [#201](https://github.com/r-dbi/DBI/issues/201) asked for this, and was closed for #203,
  now [dbi3#22](https://github.com/r-dbi/dbi3/issues/22), which is open. The deprecated `dbSetDataMappings()` was an earlier try.
- [#794](https://github.com/r-dbi/DBI/pull/794) keeps the connection in each result, so any result leads to `dbPrototypes()`.
- [#800](https://github.com/r-dbi/DBI/pull/800) lets DBI remember its own arguments of `dbConnect()`.
  `types` is for the back end, but the same code could give the warning.
- [#815](https://github.com/r-dbi/DBI/issues/815) chooses the class of the whole result. `ROW` only covers data frames inside.
- [#817](https://github.com/r-dbi/DBI/issues/817) is the plan for nested columns, also for writing them.

**Not covered by the prototype:** converting elements of arrays and fields of composite types, enum values outside of the levels, writing.
The rules for Postgres run against a list written by hand. Only the names from duckdb come from a database.

## Open questions

- May existing back ends keep defaults that lose more than the table? Recommended: until their next major version.
- Where do the helpers for names live? Recommended: in DBI, exported for back ends. Copies would soon differ.
- Warn or fail if a back end does not know `types`? Recommended: warn, since the connection is open by then.
- How do users find the SQL type of a column ([#393](https://github.com/r-dbi/DBI/issues/393))?
  Recommended: an optional column `.sql_type` in `dbColumnInfo()`. Its `type` has other names in each back end today.
- Should `ROW` be a tibble if the result is one? Recommended: yes, unless `types` has an entry for `ROW`.
- Types created after connecting? Recommended: look them up when a result first has one.
- Names with a schema, as `public.color`? Recommended: an error at first, as for unknown names.
- Does a clone, `dbConnect(con)`, keep `types`? Recommended: yes.
