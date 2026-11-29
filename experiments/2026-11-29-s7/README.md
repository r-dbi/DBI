# Moving DBI from S4 to S7

*What it measures:*
whether DBI's virtual base classes and its generics can move from S4 to S7 while installed S4 backends keep working.
Also whether S7 would simplify keeping DBI's own state on each connection
as [#794](https://github.com/r-dbi/DBI/pull/794) does with a `.dbi` slot.

*When and on what:*
2026-11-29, R 4.5.3 on Linux x86_64, S7 1.0.0 from CRAN, methods 4.5.3.
DBI 1.3.0.9018 at `c69fae6` (`main`), and the #794 branch at `a8b440e`.
RSQLite 3.53.3 and duckdb 2.0.1 as CRAN binaries built against DBI 1.3.0.
RSQLite 3.54.1 built from the CRAN source tarball against each DBI variant.
DBItest 1.8.3, testthat 3.3.2, bench 1.1.4, roxygen2 8.1.1.
[`output/versions.txt`](output/versions.txt) has the versions as the run saw them.

*What it supports:*
the investigation in [#795](https://github.com/r-dbi/DBI/pull/795).
DBI has no handbook, so no leaf cites this record yet.

## Method

[`build-dbi.R`](build-dbi.R) copies a DBI checkout, edits it, and installs it into a library of its own.
The edits are recorded as [`output/dbi-s7.diff`](output/dbi-s7.diff) and [`output/dbi-s7gen.diff`](output/dbi-s7gen.diff).

- `main`: DBI as on `main`, S4 classes and S4 generics.
- `pr794`: the #794 branch, an S4 slot `.dbi` on `DBIConnection`.
- `s7`: `DBIObject`, `DBIDriver`, `DBIConnection`, `DBIResult` and `DBIResultArrow`
  as abstract S7 classes with `package = NULL`, registered with S4 by `S4_register()`.
  `DBIConnection` has an S7 property `.dbi` of class `class_list`.
  Every generic and every other class stays S4, and so do all `setMethod()` calls in DBI.
- `s7-nodbi`: as `s7`, without the `.dbi` property.
- `s7gen`: S4 classes, with `dbConnect()` and `dbDisconnect()` as S7 generics (`new_generic()`).

The scripts, each run against these libraries:

- [`naming.R`](naming.R): the S4 name `S4_register()` gives an S7 class.
- [`abstract.R`](abstract.R): S7 dispatch, `S7_inherits()` and `prop()` on an S4 subclass of an abstract and of a concrete S7 class.
- [`installed-backends.R`](installed-backends.R): the RSQLite and duckdb binaries, not reinstalled, with each DBI variant.
- [`probe-backend.sh`](probe-backend.sh): [`probebackend/`](probebackend/), a minimal S4 backend
  with `importClassesFrom(DBI, ...)`, `importMethodsFrom(DBI, ...)` and `exportMethods()`.
  `R CMD check` against each variant, then each installed copy loaded with each variant.
- [`generics-s7.R`](generics-s7.R): two tiny S4 backends against `s7gen`.
  One uses `setMethod()` and `import(DBI)`, the other `S7::method<-` and `S7_on_load()`.
- [`s7-subclass-cache.R`](s7-subclass-cache.R): whether a subclass in another package sees properties
  that its S7 parent gained after the subclass was installed.
- [`run-tests.R`](run-tests.R): the test suites of DBI and of RSQLite 3.54.1, which include DBItest, with `NOT_CRAN=true`.
- [`bench-dispatch.R`](bench-dispatch.R) and [`bench.sh`](bench.sh) with [`bench-dbgetquery.R`](bench-dbgetquery.R): timings.

[`run-all.sh`](run-all.sh) runs all of them and writes [`output/`](output/).

## Findings

### S7 base classes with S4 backends

- With the default `package`, `S4_register()` names the S4 class `DBI::DBIConnection`.
  Then `setClass(contains = "DBIConnection")` fails with "no definition was found for superclass"
  ([`output/naming.txt`](output/naming.txt)).
  With `package = NULL`, the S4 name is `DBIConnection`, and the old `contains =` works.
- With `s7`, the RSQLite 3.53.3 and duckdb 2.0.1 binaries load and work without reinstalling
  ([`output/installed-backends-s7.txt`](output/installed-backends-s7.txt)).
  Apart from the lines that name the variant and the duckdb connection's address, the output is the same as with `main`.
  It covers `is()`, `inherits()`, `validObject()`, `isVirtualClass("DBIConnection")`, `dbGetQuery()` and `dbReadTable()`.
  It also covers `dbSendQuery()`, `dbFetch()`, `show()`, `showMethods()`, and the S4 method selected for `dbGetQuery()`.
- The minimal backend passes `R CMD check` with status OK against `main`, `pr794`, `s7-nodbi` and `s7`
  ([`output/probe-backend.txt`](output/probe-backend.txt)).
  Installed against any of these four and loaded with any other of them, `dbGetQuery()` and `is(con, "DBIConnection")` work.
- The tests of DBI and of RSQLite 3.54.1, built against each variant, give the same counts with `main` and with `s7`:
  702 tests with 0 failures for DBI, 875 tests with 0 failures for RSQLite
  ([`output/tests-dbi-s7.txt`](output/tests-dbi-s7.txt), [`output/tests-rsqlite-s7.txt`](output/tests-rsqlite-s7.txt)).
- S7 does not see S4 backend objects as instances of DBI's S7 classes
  ([`output/abstract.txt`](output/abstract.txt), [`output/probe-backend.txt`](output/probe-backend.txt)).
  For an S4 subclass of an abstract S7 class, S7 finds no method registered for the parent, and `S7_inherits()` returns `FALSE`.
  `prop()` does not return within 5 s, even for a property that exists.
  For a concrete S7 parent, all three work.
  For backends installed against S4 DBI, `prop()` errors because the object is not an S7 object.
  So with S4 backends, DBI's S7 classes are S4 classes in practice, and DBI code has to keep using S4 tools on them.

### S7 generics with S4 classes

- With `s7gen`, the RSQLite binary does not load:
  "Functions found when exporting methods from the namespace 'RSQLite' which are not S4 generic: 'dbConnect', 'dbDisconnect'"
  ([`output/installed-backends-s7gen.txt`](output/installed-backends-s7gen.txt)).
  The minimal backend installed against `main` loads with a warning and `dbConnect()` finds no method;
  installed against `s7gen`, it fails to install ([`output/probe-backend.txt`](output/probe-backend.txt)).
- A backend with `import(DBI)` and `setMethod("dbConnect", ...)` installs.
  But `setMethod()` creates a new S4 generic in the backend's namespace, and `DBI::dbConnect()` finds no method
  ([`output/generics-s7.txt`](output/generics-s7.txt)).
- A backend that registers its methods with `S7::method(dbConnect, getClass("...")) <-` works.
  It calls `S7_on_load()` in `.onLoad()` and `S7_on_build()` at the top level.
  That is a source change and a reinstall for every backend, generic by generic.
- An S7 generic dispatching on an S4 object took a median of 98 µs per call
  ([`output/bench-dispatch.txt`](output/bench-dispatch.txt)).
  An S4 generic took 0.68 µs, and an S7 generic on an S7 object 5.1 µs.
- A side observation, not investigated:
  when two test packages defined S4 classes of the same name, the S7 method registered for the second one was not found.

### Per-object state, the subject of #794

- Whether a backend's connection has `.dbi` depends on the DBI version the backend was installed against
  ([`output/probe-backend.txt`](output/probe-backend.txt)).
  This holds for an S4 slot (`pr794`) and for an S7 property (`s7`) alike.
  Installed against `pr794` or `s7`, `con@.dbi` is `list()` when loaded with `pr794` or `s7`;
  loaded with `s7gen`, `dbConnect()` fails, and the backend cannot be installed against `s7gen` at all.
  Installed against `main` or `s7-nodbi`, `con@.dbi` fails with "no slot of name", and `attr(con, ".dbi")` is `NULL`.
  The RSQLite and duckdb binaries behave as the latter.
- S7 subclasses cache their parent too ([`output/s7-subclass-cache.txt`](output/s7-subclass-cache.txt)).
  An S7 subclass installed against a parent with property `a` lists only `a` and its own property after the parent gains `b` and `d`.
  `x@b` fails with "Property not found" until the subclass is reinstalled.
  S4 subclasses of an S7 class behave like S4 subclasses of an S4 class.
- A dynamic property, a property with a getter, does not reach S4 subclasses.
  `S4_contains()` refuses a parent with one:
  "Can't extend S7 class <base7::Base> with S4 because property d has a custom getter or setter".
  With a plain `contains = "base7::Base"`, as DBI backends write it, the class installs.
  The property then becomes an ordinary slot holding `character(0)`, without the getter.
- Because a new slot or property reaches only backends installed against the new DBI, as shown above,
  the `attr()` workaround of #794 stays necessary under S7.

### Costs

- S7 1.0.0 depends on R (>= 4.2.0) and imports methods and utils; DBI declares R (>= 3.0.0).
  S7 had 119 strong reverse dependencies on CRAN on 2026-11-29.
- roxygen2 8.1.1 documents S7 classes, generics and methods, since 8.0.0 according to its NEWS.
  Whether DBI's roxygen setup produces the same exports and Rd files for S7 classes was not tried:
  the variants were installed with a hand-edited `NAMESPACE`.
- `dbGetQuery()` on a ten-row RSQLite table took medians between 148 and 248 µs in three rounds
  ([`output/bench-dbgetquery.txt`](output/bench-dbgetquery.txt)).
  The four combinations, S4 or S7 DBI with the RSQLite binary or RSQLite rebuilt against it, showed no consistent order.
  With S7 base classes and S4 generics, the classes add no measurable cost to a query.
- DBItest needed no change: it passed with `s7` as with `main`.
- CRAN listed 287 packages that depend on, import or link to DBI, and 151 that suggest it, on 2026-11-29.
  With `s7`, none of them has to change or be reinstalled for the cases tested here.
  Any S7 generic would need every backend that defines a method for it to change its source and be reinstalled.
  Of the backends tested without such an update, the RSQLite binary fails to load,
  and the minimal backend loads with a warning but `dbConnect()` finds no method.

## Conclusion

DBI's base classes can become abstract S7 classes with `package = NULL`, registered with S4, with the generics kept in S4.
The installed RSQLite and duckdb binaries and a minimal S4 backend keep working unchanged.
That move gains nothing for #794, because S4 backends see the classes as S4 classes.
A new property reaches only backends reinstalled against the new DBI, as a slot does, and dynamic properties do not reach S4 subclasses.
S7 itself caches parent classes in subclasses, so even a backend rewritten in S7 would need reinstalling to see a new property.
Moving the generics to S7 breaks the installed RSQLite binary and the minimal backend installed against `main`.
The duckdb binary was not reached with that variant, because the script stops after RSQLite fails to load.
It also makes dispatch on S4 objects more than 100 times slower.
The `attr(x, ".dbi")` approach of #794 is needed with S7 as it is with S4.

## Not tested

- Backends other than RSQLite, duckdb and the minimal one, such as odbc, RPostgres, RMariaDB, bigrquery or adbi.
- A full `R CMD check` of DBI itself with S7 classes, including documentation regenerated by roxygen2.
- Objects serialized with S4 DBI and read with S7 DBI.
- Older R versions, and platforms other than Linux.

## Replicating

```sh
git -C <DBI checkout> fetch origin claude/dbconnect-args-slot
git -C <DBI checkout> worktree add /tmp/dbi-794 a8b440e
experiments/2026-11-29-s7/run-all.sh <DBI checkout> /tmp/dbi-794
```

`run-all.sh` keeps libraries, sources and logs in `$WORK`, by default `${TMPDIR:-/tmp}/s7-795`.
It expects the RSQLite 3.53.3 and duckdb 2.0.1 binaries, DBItest, testthat and roxygen2 to be installed already;
newer binaries can change the results.
It installs S7, bench and cpp11 into the default library if missing, and downloads the RSQLite 3.54.1 source tarball from CRAN.
It takes about 30 minutes.
