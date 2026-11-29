# S7 methods at the speed of S4 dispatch, and what installed backends freeze

*What it measures:*
for DBI's S7 generics made available as S4 generics with `S4_generic()` of [`2026-11-29-s7-vendored/`](../2026-11-29-s7-vendored/README.md),
what it takes to dispatch on S4 backend objects at the speed of S4 dispatch,
and why `methods::getMethod()` does not find DBI's methods there.
Also whether DBI can register its methods at load time instead of installation time,
what a backend installed against an older DBI keeps of DBI's classes, whether DBI can refresh that at load time,
and how DBI could instead refuse such a backend with a clear error.

*When and on what:*
2026-11-29, R 4.5.3 on Linux x86_64, methods 4.5.3.
The vendored, adapted S7 of the previous record (S7 1.0.0.9000), unchanged and with two further patches.
DBI 1.3.0.9018 at `225cff5`, the base of [#795](https://github.com/r-dbi/DBI/pull/795).
RSQLite 3.54.1 and duckdb 2.0.1 as binaries from the Posit package manager, built for R 4.5.0 against CRAN's DBI,
which is 1.3.0 in this environment's default library.
They were installed into a library of their own for this run, as the default library had none, and never rebuilt.
DBItest 1.9.0 (the previous record had 1.9.0.9000), testthat 3.3.2, bench 1.1.4.
[`output/versions.txt`](output/versions.txt) has the versions as the run saw them.

*What it supports:*
the investigation in [#795](https://github.com/r-dbi/DBI/pull/795) and its stacked PR [#804](https://github.com/r-dbi/DBI/pull/804),
and the question of per-object DBI state in [#794](https://github.com/r-dbi/DBI/pull/794).
DBI has no handbook, so no leaf cites this record yet.

## The two patches

[`build-s7.sh`](build-s7.sh) copies the vendored S7 of the previous record, applies the patches,
and installs four builds, each into a library of its own; the vendored copy itself is not changed.

- `S7v`: the vendored S7 as is.
- `S7m`, with [`S7-s4-dispatch.diff`](S7-s4-dispatch.diff):
  `S4_generic()` links the S7 generic to the S4 generic in the S7 generic's method table, which is saved with the package.
  `method<-` on a linked generic also registers the method with `methods::setMethod()`,
  if S4 knows every class of the signature:
  S4 classes, S7 classes registered with `S4_register()`, S3 classes registered with `setOldClass()`,
  base types other than `class_double`, `class_missing`, `NULL`, and `class_any` next to another class.
  `S4_generic()` does the same for methods registered before it.
  `method(generic, signature) <- NULL` removes the S4 copy.
  Methods for other classes, and the signature with `class_any` alone, are reached through the S4 default method, as before.
- `S7f`, with [`S7-fast-dispatch.diff`](S7-fast-dispatch.diff):
  `S7_obj_dispatch()` in C computes the dispatch vector of base types, S3 and S7 objects without calling R,
  and caches that of S4 objects per class name, valid while the methods package's class table holds the same definition.
  Everything else goes to `obj_dispatch()` in R, as before.
- `S7mf`: both patches.

## Method

The DBI variants, each installed into a library of its own:

- `main` and `s7v`: built by [`build-dbi.R`](../2026-11-29-s7-vendored/build-dbi.R) of the previous record,
  `s7v` with `S7v`: DBI's base classes as abstract S7 classes registered with S4,
  `dbConnect()`, `dbDisconnect()` and `dbGetQuery()` as S7 generics made available with `S4_generic()`.
- `s7m`: the source of `s7v`, installed with `S7m`, so DBI's methods for these generics are registered with S7 and S4 at top level,
  frozen into the installed package ([`build-dbi.R`](build-dbi.R)).
- `s7mo`: as `s7m`, with these registrations moved into `.onLoad` ([`output/dbi-s7mo.diff`](output/dbi-s7mo.diff)).
- `s7mr`: as `s7m`, plus a hook for the `onLoad` event of RSQLite and duckdb that rebuilds the cached definitions of their classes
  against DBI's current classes ([`dbi-refresh.R`](dbi-refresh.R), [`output/dbi-s7mr.diff`](output/dbi-s7mr.diff)).
- `stamp` and `stampi`: `main` with a slot `.dbi_abi` in `DBIObject` whose prototype is a version stamp,
  and a check that refuses a backend whose classes lack it, in `dbConnect()` or in an `initialize()` method for `DBIObject`
  ([`stale-build-dbi.R`](stale-build-dbi.R), [`stale-check.R`](stale-check.R)).

The scripts:

- The test suite of S7 1.0.0 against all four builds of S7,
  with [`s7-tests.R`](../2026-11-29-s7-vendored/s7-tests.R) of the previous record.
- [`probe-mirror.R`](probe-mirror.R), with `S7v` and `S7m`:
  which method a generic made with `S4_generic()` calls and what S7 and S4 tools report,
  for single and multiple dispatch, registered and unregistered S7 classes, base types, a union, `super()` and `callNextMethod()`.
- [`probe-dbi.R`](probe-dbi.R), with each S7 variant of DBI and the two binaries:
  `getMethod()`, `existsMethod()`, `selectMethod()`, `showMethods()` and `callNextMethod()` on DBI's method for `dbGetQuery()`,
  and the backends' connection classes as the session sees them.
- [`probe-s7backend.R`](probe-s7backend.R): the S7 backend `probes7` of the previous record,
  whose methods are registered at top level and again by `S7_on_load()`, installed against `s7v`, `s7m` and `s7mo`.
- `R CMD check` of DBI `s7m` and `s7mo`, without tests and vignettes.
- [`inspect-binaries.R`](inspect-binaries.R): what the two binaries carry from their installation, read from their lazy-load databases,
  and what a session that loads them sees.
- [`class-refresh.sh`](class-refresh.sh): two tiny packages, `pkgA` and `pkgB` whose class `B` contains `pkgA`'s class `A`.
  `pkgB` is installed against `pkgA` 1.0 and loaded with `pkgA` 2.0,
  where `A` gains a slot and a superclass and a hook can refresh `B` ([`class-refresh-pkgA2.R`](class-refresh-pkgA2.R)).
- [`stale.sh`](stale.sh): the variants `stamp` and `stampi` with the two binaries and with `probebackend` of the first record,
  installed from source against each variant, for each reaction to a stale backend; also the cost of the check.
- [`run-tests.R`](../2026-11-29-s7/run-tests.R) of the first record, with `NOT_CRAN=true`:
  the test suites of DBI and of RSQLite 3.54.1, which includes DBItest, against the RSQLite binary.
- Timings with `bench::mark()`, `min_iterations = 20000` unless stated, medians, each build in its own process:
  [`bench-dispatch.R`](../2026-11-29-s7-vendored/bench-dispatch.R) of the previous record with all four builds of S7,
  [`bench-pieces.R`](bench-pieces.R) with `S7v` and `S7f`,
  and [`bench.sh`](bench.sh), three interleaved rounds of [`bench-dbi-dispatch.R`](bench-dbi-dispatch.R)
  (`dbGetQuery()` without a database) and of [`bench-dbgetquery.R`](../2026-11-29-s7/bench-dbgetquery.R) of the first record
  (`dbGetQuery()` on RSQLite, `min_iterations = 5000`) for `main`, `s7v`, `s7m` and `s7mo`.

[`run-all.sh`](run-all.sh) runs all of them and writes [`output/`](output/).

## Findings

### Where the time goes, and S4 speed by registering with S4

- With `S7v`, a generic made with `S4_generic()` costs 6.9 µs on an S4 subclass of an abstract S7 class,
  finding the S7 method for its parent,
  against 0.68 µs for an S4 generic on an S4 object in the same process
  ([`output/bench-dispatch-S7v.txt`](output/bench-dispatch-S7v.txt)).
  The S4 generic's only S4 method is the default for `ANY`, which runs S7 dispatch, so each call pays both.
- With `S7m`, the same call takes 1.09 µs against 0.85 µs for the S4 row, and 0.85 µs against 0.67 µs with `S7mf`
  ([`output/bench-dispatch-S7m.txt`](output/bench-dispatch-S7m.txt), [`output/bench-dispatch-S7mf.txt`](output/bench-dispatch-S7mf.txt)).
  S4 finds the S7 method, registered with S4, itself; what remains is the S7 generic's body, which S4 runs before dispatching.
  The rows without `S4_generic()` were slower in the `S7m` process than in the others, the S4 row included, which is run-to-run variation.
- `dbGetQuery()` without a database, on an S4 connection class whose own methods are cheap,
  took medians of 26, 32 and 32 µs with `main`, 41, 43 and 42 µs with `s7v`, 28, 32 and 33 µs with `s7m`,
  and 30, 31 and 33 µs with `s7mo`, in three interleaved rounds ([`output/bench-dbgetquery.txt`](output/bench-dbgetquery.txt)).
  `s7m` and `s7mo` are at the level of `main`.
  On RSQLite, at 146 to 232 µs a call, the four variants showed no consistent order in the same file.
- Without registering with S4, the remaining S7 dispatch splits as follows
  ([`output/bench-pieces-S7v.txt`](output/bench-pieces-S7v.txt), [`output/bench-pieces-S7f.txt`](output/bench-pieces-S7f.txt)).
  `obj_dispatch()` in R takes 1.4 µs for an S7 object and 5.1 µs for an S4 object, 3.9 µs of that in `S4_obj_dispatch()`, cached;
  `methods::getClassDef()` alone, which that cache calls to validate, takes 1.4 µs.
  The lookup in C takes 0.3 to 0.6 µs.
  Four nested closure calls take 0.6 to 0.8 µs;
  they stand in for the generic, `S7_dispatch()`, the test for a missing argument and the method.
- With `S7f`, which computes the dispatch vector in C, S7 dispatch takes 2.2 µs on S4 and S7 objects alike,
  against 6.7 and 3.4 µs with `S7v` and 0.69 µs for S4 dispatch ([`output/bench-dispatch-S7f.txt`](output/bench-dispatch-S7f.txt)).
  The rest is the closures and the bookkeeping around the method call, so a cache in C alone stays at about three times S4 dispatch.
- The test suite of S7 1.0.0 gives 615 tests with 0 failures and 3 skipped against all four builds
  ([`output/s7-tests-S7v.txt`](output/s7-tests-S7v.txt), [`output/s7-tests-S7m.txt`](output/s7-tests-S7m.txt),
  [`output/s7-tests-S7f.txt`](output/s7-tests-S7f.txt), [`output/s7-tests-S7mf.txt`](output/s7-tests-S7mf.txt)).
  `S7-s4-dispatch.diff` changes only generics made with `S4_generic()`, which the vendored S7 added.
  `S7-fast-dispatch.diff` no longer calls `obj_dispatch()` in R for the common cases, so tracing or mocking it sees fewer calls.

### `getMethod()` and the other S4 tools

- With `s7v`, `existsMethod("dbGetQuery", c("DBIConnection", "character"))` is `FALSE`, `getMethod()` errors,
  and `showMethods("dbGetQuery")` lists only `ANY`, because S4 knows only its default method
  ([`output/probe-dbi-s7v.txt`](output/probe-dbi-s7v.txt)).
- With `s7m`, `s7mo` and `s7mr`, `existsMethod()` is `TRUE` for that method and for `dbConnect()` with `DBIConnector`,
  `getMethod()` returns a `MethodDefinition` that, called directly, runs DBI's method,
  `showMethods()` lists it, and `selectMethod()` selects it for the RSQLite and duckdb connections
  ([`output/probe-dbi-s7m.txt`](output/probe-dbi-s7m.txt), [`output/probe-dbi-s7mo.txt`](output/probe-dbi-s7mo.txt)).
  `method()` still finds the same S7 method.
  `callNextMethod()` in an S4 method of a subclass reaches DBI's method with all variants, as with `main`.
- For `probes7`, the S4 copies of its methods are registered whether it was installed against `s7v` or `s7m`, once it loads with `s7m`,
  because `S7_on_load()` registers them again in its `.onLoad`
  ([`output/probe-s7backend-s7v-s7m.txt`](output/probe-s7backend-s7v-s7m.txt),
  [`output/probe-s7backend-s7m-s7m.txt`](output/probe-s7backend-s7m-s7m.txt)).
  An S7 class with a package is known to S4 as `<package>::<name>`, so `existsMethod()` needs that name.
  Registering one more S4 copy from the namespace of `probes7` after it is sealed fails;
  such a method goes through the S4 default method only.

### What changes with S4 copies: S4's rules choose

With `S7m`, S4 dispatch chooses among the S4 copies, so for classes S4 knows, S4's rules decide, not S7's
([`output/probe-mirror-S7v.txt`](output/probe-mirror-S7v.txt), [`output/probe-mirror-S7m.txt`](output/probe-mirror-S7m.txt)):

- Single dispatch on S4 classes, registered S7 classes, a union, integers, doubles, and the S7 method of an unregistered S7 class:
  the same method with both builds.
  S4 finds no copy for an object whose first class it does not know, and goes to the S4 default method, which runs S7 dispatch.
- Multiple dispatch, methods for `(Child, ANY)` and `(Parent, GrandChild)`, called with `(Child, GrandChild)`:
  S7, `method()` and `method_explain()` choose `(Child, ANY)`; with `S7m` the call runs `(Parent, GrandChild)`,
  with S4's note that the other "would also be valid".
  For `(Child, Parent)` and `(Parent, Child)` with `(Child, Child)`, both choose `(Child, Parent)`, S4 with a note of ambiguity.
- An S7 method for `list` or `integer`: S7 finds no method for a data frame or a factor, S4 finds the copy for `list` or `integer`,
  because S4's classes `data.frame` and `factor` extend those.
- An S4 method registered with `setMethod()` for `Base7` and an S7 method for its subclass `Reg7`:
  with `S7v` the S4 method wins, with `S7m` the more specific S7 method does, as it would among S4 methods.
- An S7 method that calls `callNextMethod()`: with `S7v` the call recurses until R stops it, with `S7m` it reaches the parent's method.
  `super()` works with both.
- A method registered before `S4_generic()` gets its S4 copy; one unregistered with `<- NULL` loses it.

### DBI's own methods at load time instead of installation time

- `s7mo` registers DBI's methods for its S7 generics in `.onLoad`, before `methods::cacheMetaData()` and the sealing of the namespace.
  `getMethod()`, `existsMethod()`, `showMethods()` and `selectMethod()` give the same as with `s7m`
  ([`output/probe-dbi-s7mo.txt`](output/probe-dbi-s7mo.txt)), and `dbGetQuery()` takes the same time (above).
- `R CMD check` without tests and vignettes gives one warning for `s7m` and `s7mo` alike:
  the exported S7 class objects `DBIConnection` and the others have no documentation, as already in `s7v`
  ([`output/check-dbi-s7m.txt`](output/check-dbi-s7m.txt), [`output/check-dbi-s7mo.txt`](output/check-dbi-s7mo.txt)).
  No check about S4 methods complains: the methods' aliases in `hidden_aliases` stay.
  The `.onLoad` that DBI uses must hold the registrations: `R/zzz.R` defines one too, which `R CMD build` leaves out,
  and a first run with the registrations there alone failed the examples with "Can't find method for `dbConnect(S4<DBIConnector>)`".
- The test suites of DBI (711 tests, 0 failures, 60 skipped) and of RSQLite against its binary (881 tests, 0 failures, 63 skipped)
  give the same counts with `main`, `s7v`, `s7m`, `s7mo` and `s7mr` (`output/tests-dbi-*.txt`, `output/tests-rsqlite-*.txt`).

### What a backend binary freezes, and refreshing it from DBI's side

- The binaries carry, from their installation ([`output/inspect-binaries-main.txt`](output/inspect-binaries-main.txt)):
  - class definitions `.__C__<class>` for their driver, connection and result classes;
    each holds all slots, those inherited from DBI's classes included, the prototype for each,
    and the whole superclass chain with distances, `DBIConnection` at 1 and `DBIObject` at 2 "by DBIConnection";
  - method tables `.__T__<generic>:DBI` with their methods for DBI's generics, 34 for RSQLite and 29 for duckdb;
  - RSQLite's own generics `dbBeginTransaction()`, `dbGetPreparedQuery()` and `dbSendPreparedQuery()`, and no generic of DBI's;
    both were installed against an S4 DBI, so no local generic replaces one of DBI's.
- R does not refresh them.
  With `s7v`, `DBIConnection` has the slots `.dbi`, `_S7_class` and `_S7_version`,
  but `getClass("SQLiteConnection")` and `getClass("duckdb_connection")` have the slots and superclasses as installed,
  without a warning or message while loading, also with `_R_METHODS_SHOW_CHECKSUBCLASSES=true`
  ([`output/inspect-binaries-s7v.txt`](output/inspect-binaries-s7v.txt)).
  Their connections have no slot `.dbi` and are no S7 objects for `prop()`, while `is()`, `S7_inherits()` and `validObject()` pass
  ([`output/probe-dbi-s7m.txt`](output/probe-dbi-s7m.txt)).
- The two tiny packages show the same without DBI ([`output/class-refresh.txt`](output/class-refresh.txt)):
  loaded with `pkgA` 2.0, `B` has neither the new slot nor the new superclass,
  `new()` in `pkgB` makes objects without the slot, `extends("B", "Base")` is `FALSE`,
  a method for `Base` is not found for them, and `validObject()` passes.
  The methods package caches a namespace's class definitions as stored when the namespace loads (`methods:::.cacheClass()`);
  it updates subclasses of another package only in `methods:::.checkSubclasses()`, which runs when a superclass relation is added,
  and never ran here.
- A hook for `pkgB`'s `onLoad` event, set in `pkgA`'s `.onLoad`, replaces the cached definition of `B`.
  It calls `setClass()` for `B` in a new environment with `package = "pkgB"`,
  with `B`'s own slots and prototype and its direct superclasses.
  The namespace's copy stays as installed, as the namespace is sealed by then.
  After that, `getClass("B")` has the new slot and superclass, `new()` in `pkgB` makes objects with the new slot and its prototype,
  `is(b, "Base")` and `extends("B", "Base")` are `TRUE`, the method for `Base` is found, and `validObject()` passes.
- `s7mr` does the same for all classes of RSQLite and duckdb that extend `DBIObject`
  ([`output/probe-dbi-s7mr.txt`](output/probe-dbi-s7mr.txt)):
  new connections of both binaries have the slots `.dbi`, `_S7_class` and `_S7_version`,
  `con@.dbi` and `prop(con, ".dbi")` return `list()`, `con@.dbi <- list(a = 1)` works,
  and `is()`, `S7_inherits()`, `validObject()` and `dbGetQuery()` work.
  `prop(con, ".dbi") <- list(a = 1)` fails S7's validation with "Underlying data is corrupt",
  a limit of S7 on S4 objects rather than of the refresh.
  RSQLite's test suite passes as with `main` ([`output/tests-rsqlite-s7mr.txt`](output/tests-rsqlite-s7mr.txt)), and
  [`output/inspect-binaries-s7mr.txt`](output/inspect-binaries-s7mr.txt) shows the refreshed definitions.
- The hook needs the package's name before the package loads:
  `packageEvent()` takes one name, and `s7mr` names RSQLite and duckdb.
  Objects created before the refresh, or saved and read back, keep the old layout.

### Refusing a stale backend on purpose

- With `stamp` and `stampi`, `DBIObject` has a slot `.dbi_abi` with prototype `2L` ([`output/dbi-stamp.diff`](output/dbi-stamp.diff)).
  A backend installed from source against either copies it into its class definitions;
  the binaries, installed against DBI 1.3.0, lack it.
- With `stamp`, `dbConnect()` on the driver of either binary stops before dispatching ([`output/stale.txt`](output/stale.txt)).
  It signals one error of class `DBI_stale_backend` without a call, naming the package and saying to reinstall it.
  The driver exists, no connection is made.
  With `stampi`, an `initialize()` method for `DBIObject` stops already at `RSQLite::SQLite()` and `duckdb::duckdb()`.
- `probebackend`, installed from source against `stamp`, passes `R CMD check` with status OK, and connects and queries with both variants;
  its connection has `.dbi_abi` 2.
- The escape hatch, `options(DBI.stale_backend = "warn")` or the environment variable `R_DBI_STALE_BACKEND=warn`,
  gives the same text as a warning, once per class and session, and the binaries then work;
  `"none"` skips the check.
- The check takes 2.5 µs once a class has passed, against 0.15 µs for an empty function,
  on a `dbConnect()` of about 50 to 60 µs with `probebackend`.
  The `initialize()` method of `stampi` raises `probebackend::Probe()` from 4.7 µs to 52 µs,
  because every `new()` of a DBI class now runs it.

### Who would rebuild stale binaries

Read from the sources on 2026-11-29; not measured.

- CRAN's policy ([CRAN Repository Policy](https://cran.r-project.org/web/packages/policies.html)) says Windows and macOS binaries
  "are made automatically by batch jobs", and that an update that changes a package's API is preceded by contacting the maintainers of affected packages,
  who get "at least 2 weeks, ideally more".
  The [ReadMe of the Windows binaries](https://cran.r-project.org/bin/windows/contrib/4.5/ReadMe) says they appear "about 1-3 days after the sources have been published".
  Neither says whether a package's binaries are rebuilt when a dependency changes.
- [Posit Package Manager's documentation](https://docs.posit.co/rspm/admin/serving-binaries.html) says that when a package is updated,
  it "also rebuilds any dependent packages that use `LinkingTo`".
  RSQLite has DBI in `Imports` and links to cpp11 only, duckdb has DBI in `Depends` and links to nothing
  ([`output/inspect-binaries-main.txt`](output/inspect-binaries-main.txt)), so by this rule an update of DBI rebuilds neither.
- Unverified: mailing-list posts on the r-devel, r-package-devel and r-sig-mac lists, as summarized by a web search,
  say CRAN rebuilds Windows binaries of reverse dependencies and has not done so for macOS;
  a 2026 report on the R developer blog describes a planned versioning of rebuilt binaries.
  The lists could not be reached from this session.
  No documentation was found on whether r-universe rebuilds a package when a dependency changes.
- Analysis, not measured: a source install against the new DBI has fresh class definitions,
  so `R CMD check` of a backend's unchanged source passes, as for `probebackend`,
  and reverse-dependency checks would not see the break; only binaries built before it break.
  Forcing new releases would need a break in the backends' source,
  for example DBI requiring each backend to declare the DBI version it was written for,
  and failing installation or `dbConnect()` without it.
  That is an API change in the sense of CRAN's policy, with notice to every backend's maintainer.

## Conclusion

S7 methods for DBI's generics reach the speed of S4 dispatch on S4 backend objects
when `method<-` also registers them with S4 for classes S4 knows; `getMethod()` and the other S4 tools then find them too.
The price is that S4's rules choose among those methods, which differs from S7's for multiple dispatch, for S3 classes such as data frames,
and for S4 methods of less specific classes, so `method()` and `method_explain()` can name another method than the one called.
Dispatch in C without registering with S4 brings S7 dispatch from 3.4 to 6.7 µs down to 2.2 µs, still about three times S4 dispatch.
DBI can register these methods in `.onLoad` instead of at top level with the same results.
Backend binaries keep the class definitions of the DBI they were installed against, and R does not refresh them;
DBI can refresh them from a hook for each named backend's load, which makes a new slot such as `.dbi` reach old binaries' connections,
or refuse them with a clear error that a stamp in `DBIObject` makes detectable.
Refusing them breaks binaries only, not source installs or reverse-dependency checks.

## Not tested

- Generics of DBI other than the three, and DBI's other methods.
- Roxygen with methods registered in `.onLoad`: the variants edit `NAMESPACE` and the Rd files are those of `main`.
- `R CMD check` of DBI with tests and vignettes, and of `probes7` against `s7m`.
- The test suite of duckdb, and of DBI and RSQLite with `stamp` and `stampi`.
- Backends other than RSQLite, duckdb, `probebackend` and `probes7`, such as odbc, and odbc's use of `getMethod()` in particular.
- Keeping S7's rules while dispatching at S4 speed,
  for example by caching S7's choice in S4's table of inherited methods instead of registering copies.
- Registering S4 copies only where S4 and S7 choose alike, such as single dispatch on S4 classes.
- A refresh hook for backends DBI does not name, for example from DBI's reverse dependencies among installed packages;
  refreshing at `dbConnect()` instead; and objects saved with an old layout.
- A stamp check when a backend's namespace loads.
- A redefined S4 class in a running session, which the cache in C does not notice unless the class table's entry changes.
- Older R versions, and platforms other than Linux.

## Replicating

```sh
[BACKENDS=<library>] experiments/2026-11-29-s7-s4-dispatch/run-all.sh <DBI checkout>
```

`run-all.sh` keeps libraries, sources and logs in `$WORK`, by default `${TMPDIR:-/tmp}/s7-s4-dispatch`.
It expects the RSQLite and duckdb binaries, DBItest, testthat and bench in the default library or in `BACKENDS`;
the recorded run had them in `$WORK/lib/backends`, and other binaries can change the results.
It downloads the source tarballs of S7 1.0.0 and RSQLite 3.54.1 from CRAN.
It takes about 20 minutes.
The recorded output replaces the work directory by `$WORK`, the default R library by `<R library>`, and the home directory by `~`.
