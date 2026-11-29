# Moving DBI to S7 with an adapted S7

*What it measures:*
whether a copy of S7, adapted to fix the limitations that [`2026-11-29-s7/`](../2026-11-29-s7/README.md) found,
lets DBI move its base classes and some of its generics to S7
while backends installed against the S4 DBI keep working without reinstalling.
Also what that costs in dispatch time.

*When and on what:*
2026-11-29, R 4.5.3 on Linux x86_64, methods 4.5.3.
S7 1.0.0 from CRAN, and the adapted copy of it in [`S7/`](S7/), installed as S7 1.0.0.9000.
DBI 1.3.0.9018 at `225cff5` (`main`).
RSQLite 3.54.1 and duckdb 2.0.1 as binaries from the Posit package manager, built against DBI 1.3.0, not reinstalled.
RSQLite 3.54.1 is a newer binary than the 3.53.3 of the earlier record.
DBItest 1.9.0.9000, testthat 3.3.2, bench 1.1.4.
[`output/versions.txt`](output/versions.txt) has the versions as the run saw them.

*What it supports:*
the investigation in [#795](https://github.com/r-dbi/DBI/pull/795), and the issue drafts for S7 in [`issue-drafts/`](issue-drafts/).
DBI has no handbook, so no leaf cites this record yet.

## The adapted S7

[`S7/`](S7/) holds `DESCRIPTION`, `LICENSE`, `NAMESPACE`, `R/` and `src/` of the CRAN source tarball of S7 1.0.0,
with the changes in [`S7.diff`](S7.diff), under S7's MIT license ([`S7/LICENSE.md`](S7/LICENSE.md) has the text).
[`vendor-s7.sh`](vendor-s7.sh) downloads the tarball, checks its SHA-256, and writes `S7.diff`.
The changes:

- `prop()` accepts an S4 object that carries a stored S7 class, as `check_is_S7()` already did.
  `prop<-` goes through the same check, but was not tried on such an object.
  The C code that signals the error no longer loops forever when the two checks disagree.
- An S4 class that `S4_register()` created for an S7 class dispatches and registers under the S7 class's name,
  so S7 methods for an S7 class reach objects of S4 subclasses of it.
  This changes behavior for code that uses S7 alone: for a registered abstract S7 class `A`,
  `method(g, methods::getClass("A")) <-` stored its method under `S4/A` and now stores it under `A`,
  the key of `method(g, A) <-`, so each of the two now overwrites the other.
- `S7_inherits()` uses `methods::is()` for an S4 object and an S7 class registered with S4.
- `S4_register()` accepts a concrete S7 class whose parent is an abstract S7 class registered with S4.
- The dispatch vector of an S4 object is cached per class definition.
- A new `S4_generic()` creates an S4 generic of the same name for an S7 generic and links the two.
  The S4 generic runs the S7 generic's body with `S7_dispatch()` replaced by `standardGeneric()`.
  S4 methods come first; the S4 default method dispatches on the S7 generic's methods.
  `method<-`, `method()` and `method_explain()` given the S4 generic use the S7 generic.

The copy is not the upstream release:
its `DESCRIPTION` keeps S7's authors, as its MIT license requires, but drops the `Repository: CRAN` field and says so,
and problems with it belong to [#795](https://github.com/r-dbi/DBI/pull/795), not to S7's maintainer.
No tests were added for the changes.

DBI uses the adapted S7 as a separate package, installed into a library of its own, not vendored into DBI's `R/`.
S7 has compiled code and defines classes and methods in its own namespace that S7 classes elsewhere refer to,
so a copy inside DBI would add compiled code to DBI and two definitions of S7's classes to a session that also loads S7.
The changes are meant for S7 itself, so DBI depends on S7 (>= 1.0.0.9000) as it would on a release that has them.

## Method

[`build-dbi.R`](build-dbi.R) copies a DBI checkout, edits it, and installs it into a library of its own;
[`output/dbi-s7v.diff`](output/dbi-s7v.diff) has the edits.

- `main`: DBI as on `main`, S4 classes and S4 generics.
- `s7v`: for the adapted S7.
  `DBIObject`, `DBIDriver`, `DBIConnection`, `DBIResult` and `DBIResultArrow` as abstract S7 classes with `package = NULL`,
  registered with S4, as the variant `s7` of the earlier record.
  `DBIConnection` has an S7 property `.dbi`, and the S7 class objects are exported.
  `dbConnect()`, `dbDisconnect()` and `dbGetQuery()` are S7 generics made available as S4 generics with `S4_generic()`.
  DBI's own methods for them, for `DBIConnector` and for `DBIConnection` with `character`, are registered with `method<-`.
  `dbConnect()` loses its `valueClass`.
  All other generics and methods stay S4.

The scripts:

- [`s7-tests.R`](s7-tests.R): the test suite of S7 1.0.0, against CRAN S7 and the adapted S7.
- [`abstract.R`](../2026-11-29-s7/abstract.R) of the earlier record, against both:
  S7 dispatch, `S7_inherits()` and `prop()` on an S4 subclass of an abstract and of a concrete S7 class.
- [`register-child.R`](register-child.R), against both:
  `S4_register()` of a concrete S7 class with an abstract parent registered with S4.
- [`installed-backends.R`](../2026-11-29-s7/installed-backends.R) of the earlier record:
  the RSQLite and duckdb binaries with `main` and `s7v`.
- [`probe-backends.sh`](probe-backends.sh): `R CMD check` and installation of two minimal backends.
  Then each installed copy loaded with each variant.
  [`probebackend`](../2026-11-29-s7/probebackend/) is the S4 backend of the earlier record.
  [`probes7/`](probes7/) is an S7 backend whose classes extend DBI's S7 classes,
  with methods registered with `method<-` for the three S7 generics and for DBI's S4 generics.
- [`s7-tools.R`](s7-tools.R): S7 tools on connections of the two binaries and the two minimal backends, in one session with `s7v`.
  Also S4 code that refers to DBI's method for `dbGetQuery()`.
- [`run-tests.R`](../2026-11-29-s7/run-tests.R) of the earlier record, with `NOT_CRAN=true`:
  the test suite of DBI, and that of RSQLite 3.54.1, which includes DBItest, against the RSQLite binary.
- [`bench-dispatch.R`](bench-dispatch.R), and [`bench.sh`](bench.sh) with [`bench-dbgetquery.R`](../2026-11-29-s7/bench-dbgetquery.R):
  timings.

[`run-all.sh`](run-all.sh) runs all of them and writes [`output/`](output/).

## Findings

### The adapted S7 on its own

- The test suite of S7 1.0.0 passes against CRAN S7 and against the adapted S7 alike:
  615 tests with 0 failures and 3 skipped
  ([`output/s7-tests-cran.txt`](output/s7-tests-cran.txt), [`output/s7-tests-vendored.txt`](output/s7-tests-vendored.txt)).
  No tests were added for the changes.
- For an S4 subclass of an abstract S7 class, CRAN S7 finds no S7 method for the parent, `S7_inherits()` returns `FALSE`,
  and `prop()` does not return within 5 s ([`output/abstract-cran.txt`](output/abstract-cran.txt)).
  The adapted S7 finds the method, returns `TRUE`, and `prop()` returns the value
  ([`output/abstract-vendored.txt`](output/abstract-vendored.txt)).
- `S4_register()` of a concrete S7 class with an abstract parent registered with S4 fails with CRAN S7
  ("inconsistent old-style class information"), and an S4 method for the parent then does not reach it.
  With the adapted S7, both work
  ([`output/register-child-cran.txt`](output/register-child-cran.txt), [`output/register-child-vendored.txt`](output/register-child-vendored.txt)).

### DBI with S7 classes and S7 generics, and backends installed against S4 DBI

- The RSQLite 3.54.1 and duckdb 2.0.1 binaries load and work with `s7v` without reinstalling
  ([`output/installed-backends-s7v.txt`](output/installed-backends-s7v.txt)).
  The output differs from that with `main` ([`output/installed-backends-main.txt`](output/installed-backends-main.txt)) in four ways only,
  apart from the variant's name and the duckdb connection's address.
  `DBIConnection` is an S7 class, and `S7_inherits(con, DBIConnection)` is `TRUE` for both connections.
  The S4 method selected for `dbGetQuery()` is the S4 default method, defined for `ANY`, which finds DBI's S7 method.
  `showMethods("dbConnect")` lists `ANY` instead of `DBIConnector`, whose method is now an S7 method.
- The test suite of RSQLite 3.54.1, which includes DBItest, run against the RSQLite binary,
  gives 881 tests with 0 failures and 63 skipped with `main` and with `s7v`
  ([`output/tests-rsqlite-main.txt`](output/tests-rsqlite-main.txt), [`output/tests-rsqlite-s7v.txt`](output/tests-rsqlite-s7v.txt)).
  DBI's own test suite gives 711 tests with 0 failures with both
  ([`output/tests-dbi-main.txt`](output/tests-dbi-main.txt), [`output/tests-dbi-s7v.txt`](output/tests-dbi-s7v.txt)).
- The S4 backend passes `R CMD check` against `main` and against `s7v` with status OK.
  Installed against either and loaded with either, `dbGetQuery()` and `is(con, "DBIConnection")` work
  ([`output/probe-backends.txt`](output/probe-backends.txt)).
- The S7 backend passes `R CMD check` against `s7v` with status OK.
  In one session with the two binaries and the S4 backend, its connection works with DBI's generics, S4 and S7 alike
  ([`output/s7-tools-probe-main.txt`](output/s7-tools-probe-main.txt)).
- In that session, `S7_inherits(con, DBIConnection)` is `TRUE` for the connections of all four backends,
  and an S7 generic of another package with a method for `DBIConnection` dispatches to it for all four.
  `dbGetQuery()` reaches DBI's S7 method for `DBIConnection` and `character` for all four.
- `prop(con, ".dbi")` and `con@.dbi` work only for connections of classes installed against `s7v`:
  the S7 backend and the S4 backend installed against `s7v` ([`output/s7-tools-probe-s7v.txt`](output/s7-tools-probe-s7v.txt)).
  For the two binaries and the S4 backend installed against `main`, `prop()` errors because the object is not an S7 object.
  Their S4 class definitions, stored at installation, have neither the property nor the stored S7 class.
  That is the finding of the earlier record, and an adapted S7 cannot change it.
- `callNextMethod()` in an S4 method for `dbGetQuery()` reaches DBI's method, now an S7 method, through the S4 default method.
  `getMethod("dbGetQuery", c("DBIConnection", "character"))` errors, and `existsMethod()` returns `FALSE`.
  S4 code in backends that asks for one of DBI's methods by name breaks when that method moves to S7.
  A comment in DBI's `R/dbQuoteString_DBIConnection.R` names odbc as one that used `getMethod()` this way.

### Costs

- Dispatch alone, medians in two processes, the first with CRAN S7, the second with the adapted S7
  ([`output/bench-dispatch-cran.txt`](output/bench-dispatch-cran.txt), [`output/bench-dispatch-vendored.txt`](output/bench-dispatch-vendored.txt)):
  - S4 generic on an S4 object: 0.86 µs and 0.67 µs.
  - S7 generic on an S4 object: 106 µs with CRAN S7, 7.1 µs with the adapted S7.
  - S7 generic on an S7 object: 4.4 µs and 3.8 µs.
  - With `S4_generic()`: 0.92 µs for an S4 object with an S4 method, 4.0 µs for an S7 object with an S7 method,
    and 7.3 µs for an S4 subclass of an abstract S7 class that finds the S7 method for its parent.
- `dbGetQuery()` on a ten-row RSQLite table, with the RSQLite binary, took medians of 189, 196 and 203 µs with `main`
  and 202, 223 and 212 µs with `s7v`, in three interleaved rounds ([`output/bench-dbgetquery.txt`](output/bench-dbgetquery.txt)).
  `s7v` was slower in each round, by 9 to 27 µs, in this one recorded run.
  Timings vary between runs: another run of the same scripts, not recorded here, gave 10 to 40 µs, or 5 to 22 %.
  With `s7v`, the call goes through S4 dispatch to the S4 default method, then S7 dispatch on the S4 connection.
  `dbConnect()` with `dbDisconnect()`, which find RSQLite's S4 methods first, showed no consistent order.
- The move needs the changes to S7 in a release of S7.

## Issue drafts

One file per issue for [RConsortium/S7](https://github.com/RConsortium/S7), not posted:

- [`01-prop-hang-s4-subclass-abstract.md`](issue-drafts/01-prop-hang-s4-subclass-abstract.md):
  `prop()` never returns for an S4 subclass of an abstract S7 class.
- [`02-dispatch-s4-subclass-registered-class.md`](issue-drafts/02-dispatch-s4-subclass-registered-class.md):
  S7 dispatch does not find methods for an abstract S7 class from an S4 subclass of it.
- [`03-S7-inherits-s4-subclass.md`](issue-drafts/03-S7-inherits-s4-subclass.md):
  `S7_inherits()` is `FALSE` for an S4 subclass of a registered abstract S7 class.
- [`04-S4-register-child-of-abstract.md`](issue-drafts/04-S4-register-child-of-abstract.md):
  `S4_register()` fails for a concrete subclass of a registered abstract S7 class.
- [`05-dispatch-cost-s4-objects.md`](issue-drafts/05-dispatch-cost-s4-objects.md):
  S7 dispatch on S4 objects is more than ten times slower than on S7 objects.
- [`06-S4-generic-interop.md`](issue-drafts/06-S4-generic-interop.md):
  feature request for S7 generics that are also S4 generics.

## Conclusion

With the adapted S7, DBI can make its base classes S7 classes and move generics to S7 one at a time,
exporting each as an S4 generic with `S4_generic()`.
For the cases tested, backends installed against the S4 DBI keep working without reinstalling:
the RSQLite and duckdb binaries, RSQLite's test suite with DBItest, and a minimal S4 backend.
A minimal S7 backend works alongside them.
S7 tools work on the S4 backends' objects, except properties, which reach only backends installed against the S7 DBI.
The cost is S7 dispatch where DBI's own methods become S7 methods:
about 7 µs per call on an S4 object against under 1 µs for S4 dispatch,
and 5 to 14 % on a small `dbGetQuery()` on RSQLite in the recorded run.
S4 code that looks up one of DBI's methods by name with `getMethod()` breaks once that method is an S7 method.

## Not tested

- The other generics of DBI and their methods, and DBI's documentation for S7 generics made with `S4_generic()`.
- `R CMD check` of DBI itself with `s7v`.
- The test suite of duckdb.
- Backends other than RSQLite, duckdb and the minimal ones, such as odbc, RPostgres, RMariaDB, bigrquery or adbi.
- A backend that registers an S4 method for one of DBI's own classes on a generic that DBI moved to S7.
  Such a method takes precedence over the S7 methods of more specific classes.
- Redefining an S4 superclass in a running session, which the dispatch cache does not notice.
- Tests for the changes to S7: S7's own test suite passes, but no test covers what the changes add.
- Code that registers S7 methods both for a registered abstract S7 class and for its S4 class from `methods::getClass()`,
  which the adapted S7 stores under one key.
- Older R versions, and platforms other than Linux.

## Replicating

```sh
experiments/2026-11-29-s7-vendored/run-all.sh <DBI checkout>
```

`run-all.sh` keeps libraries, sources and logs in `$WORK`, by default `${TMPDIR:-/tmp}/s7-795-vendored`.
It expects the RSQLite and duckdb binaries, DBItest and testthat to be installed already;
other binaries can change the results.
It installs S7, bench and callr into the default library if missing,
and downloads the source tarballs of S7 1.0.0 and RSQLite 3.54.1 from CRAN.
It takes about 15 minutes.
The recorded output replaces the work directory by `$WORK`, the default R library by `<R library>`, and the home directory by `~`.

The issue drafts render their reprexes from [`issue-drafts/reprex/`](issue-drafts/reprex/)
with `reprex::reprex(input = <file>, venue = "gh")`, against CRAN S7;
the files ending in `-patched_reprex.md` and `06-S4-generic-proposal_reprex.md` against the adapted S7,
with its library first in `R_LIBS`.
