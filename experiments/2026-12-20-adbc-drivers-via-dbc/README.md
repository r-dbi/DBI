# ADBC drivers from dbc, and adbi's DBItest suite against them

*What it measures:*
how ADBC drivers install with [dbc](https://docs.columnar.tech/dbc) and what they ship.
Whether adbi finds them by their Driver Manager names, with no R package.
How adbi's DBItest suite fares against SQLite, DuckDB, PostgreSQL and MariaDB with those drivers and with adbcsqlite and adbcpostgresql.
And what each of the two changes to adbi in [`patches/`](patches/) does.

*When and on what:*
2026-12-20, Ubuntu 24.04.5 on x86_64, R 4.5.3.
dbc 0.3.1 with the drivers postgresql 1.13.0, mysql 0.9.0, sqlite 1.13.0 and duckdb 2.0.1, and also mysql 0.6.1 and mariadb 0.2.0.
PostgreSQL 16.16 and MariaDB 10.11.14 from Ubuntu's archive.
adbi at r-dbi/adbi@ac5d329 with the patches, DBItest 1.9.1, and adbcdrivermanager, adbcsqlite and adbcpostgresql 0.25.0.
The R packages come from Posit Package Manager's snapshot of CRAN of 2026-12-18.
[`output/versions.txt`](output/versions.txt) has all versions.

*What it supports:*
the findings and the proposal of [#812](https://github.com/r-dbi/DBI/pull/812).
The proposal is that R users install ADBC drivers with dbc, through one CRAN package that wraps it, rather than one R package per driver.
The record also supports the two adbi changes in [`patches/`](patches/).

## Method

[`run-all.sh`](run-all.sh) takes a fresh container to every file in [`output/`](output/).
The recorded run reused the container of earlier runs, in which PostgreSQL and MariaDB were already installed and configured.
dbc, its drivers and `libpq-dev` were removed by hand before it.
The builds went through ccache, which that container's `~/.R/Makevars` sets for `R CMD INSTALL`.
On a reused container where `libpq-dev` is installed, the script does not measure the build without it, so remove `libpq-dev` first.
Each R step runs in a fresh `Rscript` process.
A step that fails stops the script, after its output is written.
Only the steps whose failure is the finding are allowed to fail, and their outputs give the exit status.

1. It installs with apt the tools that it uses, and PostgreSQL and MariaDB.
   It adds `ANSI_QUOTES` to MariaDB's `sql_mode` and starts both servers.
2. It installs dbc 0.3.1 with its official script, `curl -LsSf https://dbc.columnar.tech/install.sh | sh -s -- --version 0.3.1`.
   Then it runs `dbc install postgresql=1.13.0`, and likewise for `mysql`, `sqlite` and `duckdb`.
   It also installs `mysql=0.6.1` and `mariadb=0.2.0` with `ADBC_DRIVER_PATH`, each into a directory of its own.
   It records the manifests, the files, and how the PostgreSQL driver links libpq.
   It also records what the registry offers for each driver, with `dbc info`.
3. It installs the R packages from the snapshot into a library of its own, which R uses instead of the user's library.
   It builds adbcpostgresql, which the snapshot has only as source, once without `libpq-dev`, and then installs `libpq-dev`.
4. It creates a role on each server, with a password generated at run time and kept outside the record.
5. It clones adbi and makes three checkouts of `ac5d329`, applying the patches with `git am`.
   `adbi-1` has the first patch, `adbi-a` the second only, and `adbi-b` both.
   Each goes into a private library that comes first in `R_LIBS`.
6. It runs `devtools::test()` and `lintr::lint_package()` on `adbi-1` and `adbi-b`, and `R CMD check --no-manual` on `adbi-b`.
   It also runs the test of the first patch without its fix.
   And it runs the DBItest suite with backends that cannot be used.
7. [`smoke.R`](smoke.R) connects through each Driver Manager name, with `adbi-a` and with `adbi-b`.
   It runs `SELECT 1`, writes, overwrites and reads back a table, and asks for the type of a blob and of a double.
   [`numeric.R`](numeric.R) shows how `1.5` arrives from PostgreSQL through both PostgreSQL drivers.
8. [`dbitest.R`](dbitest.R) runs adbi's DBItest suite with `testthat::test_local()` and `NOT_CRAN=true`.
   It runs once per backend with `adbi-a`, condition (a), and once with `adbi-b`, condition (b).
   The backends are `adbcsqlite`, `sqlite`, `duckdb`, `adbcpostgresql`, `postgresql` and `mysql`.
   A seventh, `mysql-old`, is `mysql` with `ADBC_DRIVER_PATH` naming the directory of mysql 0.6.1.
   The runs go one after the other, each in an empty database of its own.
9. [`summary.R`](summary.R) compares the runs.

The two patches apply with `git am` to `ac5d329` in order, and the second also applies alone.

- [`patches/0001-fix-Blob-type-for-DuckDB-MySQL-and-MariaDB-connectio.patch`](patches/0001-fix-Blob-type-for-DuckDB-MySQL-and-MariaDB-connectio.patch)
  maps the vendor names `duckdb`, `MySQL` and `MariaDB` to the blob type `BLOB`, with a test and a NEWS bullet.
  RMariaDB 1.4.0 uses `BLOB` too.
  In MySQL and MariaDB, `BLOB` holds at most 65,535 bytes, while `LONGBLOB` would hold up to 4 GB.
- [`patches/0002-test-Choose-the-backend-of-the-DBItest-suite-with-AD.patch`](patches/0002-test-Choose-the-backend-of-the-DBItest-suite-with-AD.patch)
  lets `ADBI_TEST_BACKEND` choose the backend of adbi's DBItest suite.
  The choices are `adbcsqlite` and `adbcpostgresql`, and the Driver Manager names `sqlite`, `duckdb`, `postgresql` and `mysql`.
  PostgreSQL and MySQL read their URI from `ADBI_TEST_POSTGRESQL_URI` and `ADBI_TEST_MYSQL_URI`.
  A backend that `ADBI_TEST_BACKEND` names but that cannot be used is an error, not a skip.
  The error also stops `load_all()`, which sources the helper that makes the context; this is intended.
  Without `ADBI_TEST_BACKEND`, the suite runs against adbcsqlite as it does at `ac5d329`.
  It is then skipped if DBItest or adbcsqlite is missing.
  The placeholders are `$1` for PostgreSQL, `?` for MySQL, `?` and `$1` for DuckDB, and adbi's four otherwise.
  adbi's tweaks and skip list stay as they are.

A spec counts as an error if it stopped with an error, as failed if an expectation failed, and as skipped if it called `skip()`.
DBItest reports the specs on adbi's skip list in one block per group, which is not counted.
The scripts replace the password by `<password>`, the scratch directory by `<work>` and the private libraries by `<lib>`.
They replace the adbi checkouts by `<adbi checkout>`, the DBI checkout by `<DBI checkout>`, and the home directory by `~`.
They strip trailing spaces and the addresses that `ldd` prints.
When the script ends or stops, it fails if the record holds the password, a URI with credentials, or a path of the machine.
What R steps, `R CMD INSTALL` and `R CMD build` write to standard error is in [`output/stderr/`](output/stderr/).
Only the `download.packages()` call that fetches adbcpostgresql's source keeps its standard error in `<work>/logs`.

What is pinned:

- adbi's base commit and the patches.
- The dbc binary and every driver, by version.
- The R packages, by the date of the snapshot.

What is not:

- R itself and its base and recommended packages, which come with the container.
- The packages from Ubuntu's archive, including PostgreSQL and MariaDB.
- dbc's install script, which the script fetches as it is and asks for dbc 0.3.1.

## Findings

### Installation

From [`output/dbc-install.txt`](output/dbc-install.txt) and [`output/dbc-registry.txt`](output/dbc-registry.txt).
The files that each driver ships are in [`output/driver-files.txt`](output/driver-files.txt).
How the PostgreSQL drivers link libpq is in [`output/postgresql-driver-linking.txt`](output/postgresql-driver-linking.txt).
The R packages are in [`output/r-packages.txt`](output/r-packages.txt).
The build without `libpq-dev` is in [`output/adbcpostgresql-without-libpq-dev.txt`](output/adbcpostgresql-without-libpq-dev.txt).

- The official script installed dbc 0.3.1 to `~/.local/bin` in about a second.
  #812 had 0.3.0 on 2026-09-20.
- `dbc install` took at most two seconds per driver, counted in whole seconds.
  On the day of the run, `dbc info` gives postgresql 1.13.0, mysql 0.9.0, sqlite 1.13.0, duckdb 2.0.1 and mariadb 0.2.0 as current.
  #812 had postgresql 1.12.0, mysql 0.6.1, sqlite 1.12.0 and duckdb 1.5.5.
  `dbc install mysql=0.6.1` installs an older version on request.
- Each driver is a shared library with a `.sig` file and its license, in `~/.config/adbc/drivers/<name>_linux_amd64_v<version>/`.
  Next to it is a manifest `<name>.toml` that names the library by its absolute path for `linux_amd64`.
  The libraries take 96.5 MB for DuckDB, 46.5 MB for MySQL, 10.6 MB for PostgreSQL and 4.2 MB for SQLite.
- dbc also keeps `~/.config/columnar/dbc/uid.uuid`.
  With `ADBC_DRIVER_PATH` set, it installs into that directory and writes a `.gitignore` there.
- `ldd` of the PostgreSQL driver lists no libpq, and the library defines `PQconnectdb`, `PQexec` and `PQlibVersion` as local symbols.
  So libpq is linked in statically.
- Of the R packages, 121 were installed as binaries, and adbcpostgresql from source, as the snapshot has no binary of it.
  Without `libpq-dev`, its build fails because `libpq-fe.h` is missing.
  With it, the build succeeds, and the result links `libpq.so.5` dynamically.

### Drivers by name, with no R package

From [`output/smoke-a.txt`](output/smoke-a.txt) and [`output/smoke-b.txt`](output/smoke-b.txt).

- `adbi("sqlite")`, `adbi("duckdb")` and `adbi("postgresql")` connect, query, write, overwrite and read back a table.
  The vendor names that adbi looks up are `SQLite`, `duckdb` and `PostgreSQL`.
- mysql 0.9.0 connects to MariaDB 10.11, but every statement fails with `Unknown system variable 'server_uuid'`.
  Its vendor name, which needs no statement, is `MySQL`.
- mysql 0.6.1, loaded by the path of its manifest, works against MariaDB and also reports `MySQL`.
- The mariadb driver 0.2.0 works with a `mariadb://` URI and reports `MariaDB`.
- Without the first patch, `dbDataType()` for a blob fails on DuckDB, MySQL and MariaDB connections.
  So does `dbCreateTable()` with a blob column.
  With the patch, both use `BLOB`, as RMariaDB does.
- `dbDataType(con, 1.5)` is `DOUBLE` with every driver, because adbi takes all types but the blob from DBI's `ANSI()`.
  PostgreSQL has no such type, so `dbCreateTable()` with a double column fails there.
- With `ANSI_QUOTES` removed from the session's `sql_mode`, `dbWriteTable()` and `dbExistsTable()` still work.
  The driver quotes the names it ingests into itself.
  `dbReadTable()`, `dbCreateTable()`, `dbRemoveTable()` and a query with `dbQuoteIdentifier()` fail with a syntax error.
  After those four failures, `dbDisconnect()` reports that the connection has four unreleased child objects.

### The DBItest suite

From [`output/summary.txt`](output/summary.txt) and the runs in [`output/matrix/`](output/matrix/).
Each run has 591 specs, of which 79 are skipped.
adbi's tweaks skip 72 of them, and DBItest skips seven by itself.
Of those seven, six say "Internal: Need to enhance test_arrow_roundtrip()" and one says "No schemas available".
The numbers below are the specs that failed and those that stopped with an error.

- adbcsqlite: 0 and 0, in both conditions.
- sqlite (dbc): 1 and 0, in both conditions.
  The one is `data_type_driver`, which asks a driver loaded by name for the blob type without a connection.
  adbi's own tests assert that this fails.
- duckdb (dbc): 5 and 22 in (a), 4 and 21 in (b).
- adbcpostgresql: 71 and 67, in both conditions.
- postgresql (dbc): 72 and 67, in both conditions.
- mysql 0.9.0 (dbc), against MariaDB: 4 and 338 in (a), 3 and 338 in (b).
- mysql 0.6.1 (dbc), against MariaDB: 22 and 9 in (a), 21 and 8 in (b).

The drivers from dbc fail the same specs as the R packages' drivers, plus `data_type_driver`.

- sqlite fails only `data_type_driver`, and adbcsqlite fails none.
- postgresql and adbcpostgresql share 138 specs that do not pass, and postgresql adds `data_type_driver`.

The first patch changes these specs between (a) and (b), and no others.

- duckdb and mysql 0.6.1: `data_type_connection` from failed to passed, and `append_roundtrip_blob` from error to passed.
- mysql 0.9.0: `data_type_connection` from failed to passed.

### Causes, with both patches

From the last section of [`output/summary.txt`](output/summary.txt).
The cause for PostgreSQL's `numeric` is also shown in [`output/numeric-postgresql.txt`](output/numeric-postgresql.txt).

- PostgreSQL has three causes for 131 specs that do not pass, of 139 with the driver from dbc and 138 with adbcpostgresql.
  - 68: a `numeric` value arrives as character.
    A bare `1.5`, which DBItest uses throughout, is `numeric` in PostgreSQL.
    Both drivers send it as the Arrow extension type `arrow.opaque{string}`, which nanoarrow converts to character with a warning.
    `1.5::float8` arrives as double.
  - 33: `type "double" does not exist`, from the `CREATE TABLE` statements that adbi builds with `DOUBLE`.
  - 30: `could not determine data type of parameter`.
    adbi asks the driver for the parameters, so the driver prepares the query, and PostgreSQL cannot type `$4` in `$4 IS NULL`.
  - The others are `data_type_driver`, with the driver from dbc only, and a blob literal `X'...'` that PostgreSQL reads as a bit string.
    Then logical values that come back as logical, where adbi's tweak `logical_return` expects integers as from SQLite.
    Then `current_time`, which does not arrive as something that DBItest can coerce to a time.
    And four specs that write a table with Arrow and then find no such table.
- DuckDB, 25:
  - 10: binding several rows at once is not implemented.
  - 10 specs on closed or invalid connections stop with DuckDB's `Serialization Error: Failed to deserialize`.
    The error comes from outside the call that they expect to fail.
  - The other five are `data_type_driver`, an incompatible append that succeeds, and logical values that come back as logical.
    Then an append with its columns in another order than the table's, which puts the values into the wrong columns.
    And a table written with Arrow that a second connection does not see.
- mysql 0.9.0: 340 of 341 fail because of `server_uuid`.
- mysql 0.6.1, against MariaDB, 29:
  - 10 expect `dbBind()` to fail with the wrong number or kind of parameters.
    adbi does not check them for drivers that cannot report parameter metadata.
  - 5 concern temporary tables, which `dbListTables()`, `dbExistsTable()` and `dbListObjects()` do not see.
    `dbListFields()` fails for them.
  - 4 bind strings with escapes, and MariaDB reports a syntax error near a backslash.
  - 3 round-trip strings with quotes, which come back changed.
  - The other seven are `data_type_driver`, `CAST(0 AS SMALLINT)`, which MariaDB rejects, and `dbHasCompleted()` for a statement.
    Then an incompatible append that succeeds, and an append with its columns in another order.
    And two bound statements that the driver runs without their parameter.

### adbi's own checks

The first item is from [`output/adbi-checks-1.txt`](output/adbi-checks-1.txt) and [`output/adbi-checks-b.txt`](output/adbi-checks-b.txt).

- With the first patch, and with both, `devtools::test()` has no failure and `lintr::lint_package()` reports no lints.
  There `ADBI_TEST_BACKEND` is unset, and the DBItest suite runs against adbcsqlite.
- The test that the first patch adds fails without its fix, with `dbDataType for blob objects unknown for type foo`
  ([`output/adbi-checks-1-without-fix.txt`](output/adbi-checks-1-without-fix.txt)).
- With the second patch, a named backend whose URI is not set, whose driver is not installed, or whose name is unknown stops the run.
  The run stops while `load_all()` sources the helpers.
  The error says which ([`output/adbi-checks-backend-errors.txt`](output/adbi-checks-backend-errors.txt)).
- `R CMD check --no-manual` with both patches ends with `Status: OK` ([`output/r-cmd-check-b.txt`](output/r-cmd-check-b.txt)).
  `NOT_CRAN` is unset there, so the DBItest suite is skipped.

### Against #812

- The versions of dbc and of all four drivers have moved since 2026-09-20.
- `numeric` still arrives as `arrow.opaque{string}` with both drivers.
  It causes about half of the PostgreSQL failures, not most, and `DOUBLE` and untyped parameters cause most of the rest.
- sqlite from dbc fails one spec, not two.
- mysql 0.9.0 does not work against MariaDB at all.
  With 0.6.1, MariaDB rejects `CAST(... AS SMALLINT)` and accepts an incompatible append, as #812 says.
  No spec that fails mentions `information_schema`.
- #812 counted 652 specs at adbi 961f096, and this record counts 591.
  So the numbers of failures and errors are not comparable one to one.

## Not tested

- macOS, Windows, and Linux on arm64.
- A MySQL server; MariaDB stood in for it.
- The mariadb driver in the DBItest suite, as the second patch offers no backend for it.
- `dbc sync`, `dbc.toml` and `dbc.lock`, and the telemetry and registry terms that #812 quotes from dbc's documentation.

## Replicate

```sh
experiments/2026-12-20-adbc-drivers-via-dbc/run-all.sh
```

It needs Ubuntu 24.04 with R 4.5, bash and `sudo`.
It installs the other tools it uses with apt: curl, git, OpenSSL, Perl, and binutils for `nm`.
It also installs g++, make, pkg-config and `libpq-dev`, which building adbcpostgresql needs.
It measures the build without `libpq-dev` only if `libpq-dev` was not installed before.
It needs access to Ubuntu's archive, dbc.columnar.tech, GitHub and packagemanager.posit.co.
It installs into the system, dbc into `~/.local/bin` and the drivers into `~/.config/adbc/drivers`.
So it is meant for a disposable container.
It keeps clones, libraries, logs and the password in `$WORK`, by default `${TMPDIR:-/tmp}/adbc-drivers-via-dbc`, which it empties first.
Variables at the top of the script choose adbi's repository and base commit, the versions of dbc and the drivers, and the snapshot.
It took about ten minutes, and it rewrites [`output/`](output/).
