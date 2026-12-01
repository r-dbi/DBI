# S7 methods at the speed of S4 dispatch, and what installed backends freeze

*What it measures:*
what it takes to dispatch DBI's S7 generics on S4 backend objects at the speed of S4 dispatch.
The generics are made available as S4 generics with `S4_generic()` of [`2026-11-29-s7-vendored/`](../2026-11-29-s7-vendored/README.md).
Also why `methods::getMethod()` does not find DBI's methods there.
Also whether DBI can register its methods at load time instead of installation time.
Also what a backend installed against an older DBI keeps of DBI's classes, and whether DBI can refresh that at load time.
Also how DBI could instead refuse such a backend with a clear error.
Also whether a backend that defines its classes and methods in `.onLoad` instead of at top level escapes the freezing.

*When and on what:*
2026-11-29, R 4.5.3 on Linux x86_64, methods 4.5.3.
The vendored, adapted S7 of the previous record (S7 1.0.0.9000), unchanged and with two further patches.
DBI 1.3.0.9018 from a checkout whose files outside `experiments/` match `225cff5` except for `.Rbuildignore`.
`225cff5` is the base of [#795](https://github.com/r-dbi/DBI/pull/795).
RSQLite 3.54.1 and duckdb 2.0.1 as binaries from the Posit package manager (`Repository: RSPM`), built for R 4.5.0.
Their `DESCRIPTION` files do not record which DBI they were built against.
Their class definitions match an S4 DBI with slotless base classes, as DBI 1.3.0 in this environment's default library has.
The binaries were installed into a library of their own for this run, as the default library had none, and never rebuilt.
DBItest 1.9.0 (the previous record had 1.9.0.9000), testthat 3.3.2, bench 1.1.4.
[`output/versions.txt`](output/versions.txt) has the versions as the run saw them, with the library of each build of S7 and DBI.

*What it supports:*
the investigation in [#795](https://github.com/r-dbi/DBI/pull/795) and its stacked PR [#804](https://github.com/r-dbi/DBI/pull/804).
Also the question of per-object DBI state in [#794](https://github.com/r-dbi/DBI/pull/794).
DBI has no handbook, so no leaf cites this record yet.

## The two patches

[`build-s7.sh`](build-s7.sh) copies the vendored S7 of the previous record and applies the patches.
It installs four builds, each into a library of its own; the vendored copy itself is not changed.

- `S7v`: the vendored S7 as is.
- `S7m`, with [`S7-s4-dispatch.diff`](S7-s4-dispatch.diff):
  - `S4_generic()` links the S7 generic to the S4 generic in the S7 generic's method table, which is saved with the package.
  - `method<-` on a linked generic also registers the method with `methods::setMethod()` if S4 knows every class of the signature.
    S4 knows S4 classes, S7 classes registered with `S4_register()`, and S3 classes registered with `setOldClass()`.
    It also knows base types other than `class_double`, `class_missing`, `NULL`, and `class_any` next to another class.
  - It keeps a method that `setMethod()` registered for the same signature.
    `method(generic, signature) <- NULL` removes only S7's own copies.
    S7 recognizes a copy that it recorded with the generic in this session or in the generic's package.
  - `S4_generic()` registers S4 copies of methods registered before it.
    `S4_register()` registers S4 copies of existing methods for the class it registers.
    It does so on every linked generic that the methods package has cached.
  - Methods for other classes, and the signature with `class_any` alone, are reached through the S4 default method, as before.
- `S7f`, with [`S7-fast-dispatch.diff`](S7-fast-dispatch.diff):
  `S7_obj_dispatch()` in C computes the dispatch vector of base types, S3 and S7 objects without calling R.
  It caches that of S4 objects per class name, valid while the methods package's class table holds the same definition.
  S7's `.onLoad` hands the cache to the C code, so loading S7 again replaces it.
  Everything else goes to `obj_dispatch()` in R, as before.
- `S7mf`: both patches.

## Method

The DBI variants, each installed into a library of its own:

- `main` and `s7v`: built by [`build-dbi.R`](../2026-11-29-s7-vendored/build-dbi.R) of the previous record, `s7v` with `S7v`.
  In `s7v`, DBI's base classes are abstract S7 classes registered with S4.
  `dbConnect()`, `dbDisconnect()` and `dbGetQuery()` are S7 generics made available with `S4_generic()`.
- `s7m`: the source of `s7v`, installed with `S7m` ([`build-dbi.R`](build-dbi.R)).
  DBI's methods for these generics are registered with S7 and S4 at top level, frozen into the installed package.
- `s7mo`: as `s7m`, with these registrations moved into `.onLoad` ([`output/dbi-s7mo.diff`](output/dbi-s7mo.diff)).
- `s7mr`: as `s7m`, plus a hook for the `onLoad` event of RSQLite and duckdb
  ([`dbi-refresh.R`](dbi-refresh.R), [`output/dbi-s7mr.diff`](output/dbi-s7mr.diff)).
  The hook rebuilds the cached definitions of their classes against DBI's current classes.
- `stamp`, `stampi` and `s7stamp` ([`stale-build-dbi.R`](stale-build-dbi.R), [`stale-check.R`](stale-check.R)):
  `DBIObject` gets `.dbi_abi`, whose default is a version stamp.
  It is a slot in `stamp` and `stampi`, built from `main`, and an S7 property in `s7stamp`, built from `s7m`.
  A check refuses a backend whose classes extend `DBIObject` but lack the stamp.
  It runs in `dbConnect()`, or in `stampi` in an `initialize()` method for `DBIObject`.

The scripts:

- The test suite of S7 1.0.0 against all four builds of S7.
  It runs with [`s7-tests.R`](../2026-11-29-s7-vendored/s7-tests.R) of the previous record.
- [`probe-mirror.R`](probe-mirror.R), with `S7v` and `S7m`:
  which method a generic made with `S4_generic()` calls, and what S7 and S4 tools report.
  It covers single and multiple dispatch, registered and unregistered S7 classes, base types, a union, `super()` and `callNextMethod()`.
  It also covers classes registered with S4 after their methods, and a `setMethod()` for the signature of an S7 method.
- [`foreign-copies.sh`](foreign-copies.sh), with `S7v` and `S7m`: three tiny packages, `pkgG` with a generic made with `S4_generic()`.
  `pkgH` registers methods for it at top level and with `S7_on_load()` in `.onLoad`, one with an argument the generic lacks.
  `pkgK` registers one at top level only; a session then changes and removes these methods.
- [`probe-dbi.R`](probe-dbi.R), with each S7 variant of DBI and the two binaries:
  `getMethod()`, `existsMethod()`, `selectMethod()`, `showMethods()` and `callNextMethod()` on DBI's method for `dbGetQuery()`.
  Also the backends' connection classes as the session sees them, and S7 properties on a fresh S4 subclass of `DBIConnection`.
- [`probe-s7backend.R`](probe-s7backend.R): the S7 backend `probes7` of the previous record, installed against `s7v`, `s7m` and `s7mo`.
  Its methods are registered at top level and again by `S7_on_load()`.
- `R CMD check` of DBI `s7m` and `s7mo`, without tests and vignettes.
- [`inspect-binaries.R`](inspect-binaries.R): what the two binaries carry from their installation, read from their lazy-load databases.
  Also what a session that loads them sees.
- [`class-refresh.sh`](class-refresh.sh): two tiny packages, `pkgA` and `pkgB`, whose class `B` contains `pkgA`'s class `A`.
  `pkgB` is installed against `pkgA` 1.0 and loaded with `pkgA` 2.0.
  There, `A` gains a slot and a superclass, and a hook can refresh `B` ([`class-refresh-pkgA2.R`](class-refresh-pkgA2.R)).
- [`stale.sh`](stale.sh): the variants `stamp`, `stampi` and `s7stamp`.
  They run with the two binaries, `probebackend` of the first record and `probes7`.
  Each backend is installed from source against a variant, fresh or older, and probed with [`stale-probe.R`](stale-probe.R).
  It also probes an S4 class that does not extend `DBIObject`, and times the check with [`stale-bench.R`](stale-bench.R).
- [`run-tests.R`](../2026-11-29-s7/run-tests.R) of the first record, with `NOT_CRAN=true`:
  the test suites of DBI and of RSQLite 3.54.1, which includes DBItest, against the RSQLite binary.
- Timings with `bench::mark()`, `min_iterations = 20000` unless stated, medians, each build in its own process:
  - [`bench-dispatch.R`](../2026-11-29-s7-vendored/bench-dispatch.R) of the previous record with all four builds of S7;
  - [`bench-pieces.R`](bench-pieces.R) with `S7v` and `S7f`;
  - [`bench-register.R`](bench-register.R) with `S7v` and `S7m`: `S4_register()` with 20 linked generics of 20 methods each;
    also `method<-` for an S4 class on one of them;
  - [`bench.sh`](bench.sh), three interleaved rounds for `main`, `s7v`, `s7m` and `s7mo`:
    [`bench-dbi-dispatch.R`](bench-dbi-dispatch.R) times `dbGetQuery()` without a database;
    [`bench-dbgetquery.R`](../2026-11-29-s7/bench-dbgetquery.R) of the first record times it on RSQLite, with `min_iterations = 5000`.

- [`load-time.sh`](load-time.sh): the backends [`probeload/`](probeload/) and [`probes7load/`](probes7load/).
  They are `probebackend` with renamed classes and `probes7`, defining their classes and methods in `.onLoad` instead of at top level.
  `load-time.sh` installs them against `main` or `s7m` and runs `R CMD check` on them.
  It loads them with `main`, `s7m`, `stamp` and `s7stamp`, together with `probebackend` and `probes7`.
  [`load-probe.R`](load-probe.R) probes them.
  It reads connections saved under `main` back under `s7m` ([`load-rds.R`](load-rds.R)).
  It times loading in ten fresh processes ([`load-time.R`](load-time.R)) and dispatch ([`load-bench.R`](load-bench.R)).
- [`load-more/load-more.sh`](load-more/load-more.sh): what `load-time.sh` left untested.
  It probes class unions, a prototype, a validity method and `setOldClass()` in `.onLoad`.
  [`load-more/probeunion/`](load-more/probeunion/) has them, and a top-level copy of it serves for comparison.
  It probes a package that extends `probeload`'s class at top level and in `.onLoad` ([`load-more/probeuser/`](load-more/probeuser/)).
  It runs roxygen and `R CMD check` on [`load-more/proberoxy/`](load-more/proberoxy/), and DBItest on the four probes.
  It runs odbc at run time and loads stale and load-time backends in both orders, with and without `dbiDefineBackend()`.
  For odbc, it needs the odbc binary in `BACKENDS` and an ODBC driver for SQLite.
  The recorded run used the Ubuntu packages `unixodbc`, `odbcinst` and `libsqliteodbc`, installed with `apt-get`.

[`run-all.sh`](run-all.sh) runs all of them and writes [`output/`](output/).

## Findings

### Where the time goes, and S4 speed by registering with S4

- With `S7v`, a generic made with `S4_generic()` costs 8.6 µs on an S4 subclass of an abstract S7 class.
  The call finds the S7 method for the parent.
  An S4 generic on an S4 object costs 0.67 µs in the same process ([`output/bench-dispatch-S7v.txt`](output/bench-dispatch-S7v.txt)).
  The S4 generic's only S4 method is the default for `ANY`, which runs S7 dispatch, so each call pays both.
- With `S7m`, the same call takes 0.90 µs against 0.68 µs for the S4 row
  ([`output/bench-dispatch-S7m.txt`](output/bench-dispatch-S7m.txt)).
  With `S7mf`, it takes 1.03 µs against 0.84 µs ([`output/bench-dispatch-S7mf.txt`](output/bench-dispatch-S7mf.txt)).
  S4 finds the S7 method's S4 copy itself; what remains is the S7 generic's body, which S4 runs before dispatching.
- A first version of the patch marked each S4 copy with an attribute on the function.
  That made S4 dispatch call `methods::loadMethod()` in R: 5.9 µs instead of 0.87 µs in a comparison not kept in `output/`.
  So the patch records its copies in the S7 generic's method table instead.
- `dbGetQuery()` without a database, on an S4 connection class whose own methods are cheap, took medians in three interleaved rounds
  ([`output/bench-dbgetquery.txt`](output/bench-dbgetquery.txt)):
  - `main`: 34, 29 and 33 µs;
  - `s7v`: 43, 49 and 43 µs;
  - `s7m`: 34, 30 and 30 µs;
  - `s7mo`: 33, 32 and 30 µs.

  `s7m` and `s7mo` are at the level of `main`.
- On RSQLite, at 148 to 222 µs a call, all three S7 variants were slower than `main` in each round of the same file.
  `s7v` was slower by 27 to 58 µs, `s7m` by 21 to 39 µs and `s7mo` by 14 to 35 µs.
  Runs vary: in the previous run of this record, `s7m` was as fast as `main` in one round.
  A reviewer's rerun, relayed and not kept here, had `s7v` only 8 to 16 µs slower than `main`.
- Without registering with S4, the remaining S7 dispatch splits as follows
  ([`output/bench-pieces-S7v.txt`](output/bench-pieces-S7v.txt), [`output/bench-pieces-S7f.txt`](output/bench-pieces-S7f.txt)):
  - `obj_dispatch()` in R takes 1.14 µs for an S7 object and 4.35 µs for an S4 object;
  - the cached `S4_obj_dispatch()` alone takes 3.3 µs;
  - `methods::getClassDef()` alone, which that cache calls to validate, takes 0.92 µs;
  - the lookup in C takes 0.26 µs;
  - four nested closure calls take 0.59 µs, and 0.77 µs in the `S7f` process;
    they stand in for the generic, `S7_dispatch()`, the test for a missing argument and the method.
- With `S7f`, which computes the dispatch vector in C, S7 dispatch takes 2.6 µs on S4 and S7 objects alike
  ([`output/bench-dispatch-S7f.txt`](output/bench-dispatch-S7f.txt)).
  With `S7v`, these are 6.9 and 3.7 µs; S4 dispatch takes 0.86 µs in the `S7f` process.
  The rest is the closures and the bookkeeping around the method call.
  A cache in C alone stays at about three times S4 dispatch.
- The test suite of S7 1.0.0 gives 615 tests with 0 failures and 3 skipped against all four builds (`output/s7-tests-*.txt`).
  `S7-s4-dispatch.diff` changes only generics made with `S4_generic()`, which the vendored S7 added, and `S4_register()`.
  `S7-s4-dispatch.diff` makes `S4_register()` scan the cached S4 generics for linked ones.
  It took 26 to 41 ms per class with `S7m` and 20 to 25 ms with `S7v`, in three rounds of 50 classes.
  The session had 20 linked generics of 20 methods each and 177 S4 generics cached
  ([`output/bench-register-S7m.txt`](output/bench-register-S7m.txt), [`output/bench-register-S7v.txt`](output/bench-register-S7v.txt)).
  With the few generics of `probe-mirror.R`, the two were 27.8 and 15.6 ms.
  `method<-` for an S4 class on a linked generic took 3.3 to 3.9 ms per call with `S7m` and 1.2 to 1.8 ms with `S7v`.
  The extra time is `setMethod()` for the S4 copy.
  `S7-fast-dispatch.diff` no longer calls `obj_dispatch()` in R for the common cases, so tracing or mocking it sees fewer calls.
  `ns_S7` in S7's C code is set when the shared library is loaded.
  It already pointed to the first namespace after S7 was unloaded and loaded again, and the patch leaves it so.

### `getMethod()` and the other S4 tools

- With `s7v`, `existsMethod("dbGetQuery", c("DBIConnection", "character"))` is `FALSE` and `getMethod()` errors
  ([`output/probe-dbi-s7v.txt`](output/probe-dbi-s7v.txt)).
  `showMethods("dbGetQuery")` lists only `ANY`, because S4 knows only its default method.
- With `s7m`, `s7mo` and `s7mr`, `existsMethod()` is `TRUE` for that method and for `dbConnect()` with `DBIConnector`
  ([`output/probe-dbi-s7m.txt`](output/probe-dbi-s7m.txt), [`output/probe-dbi-s7mo.txt`](output/probe-dbi-s7mo.txt)).
  `getMethod()` returns a `MethodDefinition` that runs DBI's method when called directly.
  `showMethods()` lists it, and `selectMethod()` selects it for the RSQLite and duckdb connections.
  `method()` still finds the same S7 method.
  `callNextMethod()` in an S4 method of a subclass reaches DBI's method with all variants, as with `main`.
  Unregistering DBI's S7 method in the session also removes its S4 copy, the one frozen into the installation included.
- `probes7` gets the S4 copies of its methods whether it was installed against `s7v` or `s7m`, once it loads with `s7m`.
  `S7_on_load()` registers them again in its `.onLoad`
  ([`output/probe-s7backend-s7v-s7m.txt`](output/probe-s7backend-s7v-s7m.txt) and
  [`output/probe-s7backend-s7m-s7m.txt`](output/probe-s7backend-s7m-s7m.txt)).
  An S7 class with a package is known to S4 as `<package>::<name>`, so `existsMethod()` needs that name.
  Registering one more S4 copy from the namespace of `probes7` after it is sealed fails.
  Such a method goes through the S4 default method only.

### What changes with S4 copies: S4's rules choose

With `S7m`, S4 dispatch chooses among the S4 copies, so for classes S4 knows, S4's rules decide, not S7's
([`output/probe-mirror-S7v.txt`](output/probe-mirror-S7v.txt), [`output/probe-mirror-S7m.txt`](output/probe-mirror-S7m.txt)):

- Both builds call the same method for single dispatch on S4 classes, registered S7 classes, a union, integers and doubles.
  So they do for the S7 method of an unregistered S7 class.
  S4 finds no copy for an object whose first class it does not know, and goes to the S4 default method, which runs S7 dispatch.
- Multiple dispatch with methods for `(Child, ANY)` and `(Parent, GrandChild)`, called with `(Child, GrandChild)`, differs.
  S7, `method()` and `method_explain()` choose `(Child, ANY)`.
  With `S7m`, the call runs `(Parent, GrandChild)`, with S4's note that the other "would also be valid".
  For `(Child, Parent)` and `(Parent, Child)` with `(Child, Child)`, both choose `(Child, Parent)`, S4 with a note of ambiguity.
- For an S7 method for `list` or `integer`, S7 finds no method for a data frame or a factor.
  S4 finds the copy for `list` or `integer`, because S4's classes `data.frame` and `factor` extend those.
- For an S4 method registered with `setMethod()` for `Base7` and an S7 method for its subclass `Reg7`, the winner changes.
  With `S7v` the S4 method wins; with `S7m` the more specific S7 method does, as it would among S4 methods.
- An S7 method that calls `callNextMethod()` recurses until R stops it with `S7v`.
  With `S7m` it reaches the parent's method.
  `super()` works with both.
- A method registered before `S4_generic()` gets its S4 copy; one unregistered with `<- NULL` loses it.
- A method for an S7 class or an S3 class that `S4_register()` registers afterwards gets its S4 copy, and both builds call it.
- A method for an S3 class that `setOldClass()` registers afterwards gets no S4 copy, as S7 does not see that call.
  S4 then finds the copy of the method for `list`, the class's other class, while S7 would call the method for the S3 class.
  A package should register such a class with `S4_register()`, or with `setOldClass()` before its methods.
- A `setMethod()` for the signature of a later S7 method stays, and `<- NULL` on the S7 method leaves it, with both builds.
  So does one registered with the same function as the S7 method, and one equal to it in value.
- A copy that another package froze into its installation for the generic is replaced by `method<-` and removed by `<- NULL`
  if that package calls `S7_on_load()` in its `.onLoad` ([`output/foreign-copies.txt`](output/foreign-copies.txt)).
  `S7_on_load()` registers the method again before `methods::cacheMetaData()`, so S7 records the copy in the session.
  This holds for a copy that `setMethod()` wraps in `.local`, because the method has an argument the generic lacks.
  A package that skips `S7_on_load()`, which S7 requires for methods on another package's generic, keeps its frozen copy.
  After `method<-` in the session, S4 still calls the frozen method while `method()` names the new one, and `<- NULL` leaves it.

### DBI's own methods at load time instead of installation time

- `s7mo` registers DBI's methods for its S7 generics in `.onLoad`, before `methods::cacheMetaData()` and the sealing of the namespace.
  `getMethod()`, `existsMethod()`, `showMethods()` and `selectMethod()` give the same as with `s7m`
  ([`output/probe-dbi-s7mo.txt`](output/probe-dbi-s7mo.txt)).
  `dbGetQuery()` takes the same time (above).
- `R CMD check` without tests and vignettes gives one warning for `s7m` and `s7mo` alike
  ([`output/check-dbi-s7m.txt`](output/check-dbi-s7m.txt), [`output/check-dbi-s7mo.txt`](output/check-dbi-s7mo.txt)).
  The exported S7 class objects `DBIConnection` and the others have no documentation, as already in `s7v`.
  No check about S4 methods complains, as the methods' aliases in `hidden_aliases` stay.
- The registrations must be in the `.onLoad` that DBI uses.
  `R/zzz.R` defines one too, which `R CMD build` leaves out.
  A first run with the registrations there alone failed the examples with "Can't find method for `dbConnect(S4<DBIConnector>)`".
- The test suites of DBI (711 tests, 0 failures, 60 skipped) and of RSQLite against its binary (881 tests, 0 failures, 63 skipped)
  give the same counts with `main`, `s7v`, `s7m`, `s7mo` and `s7mr` (`output/tests-dbi-*.txt`, `output/tests-rsqlite-*.txt`).

### What a backend binary freezes, and refreshing it from DBI's side

- The binaries carry, from their installation ([`output/inspect-binaries-main.txt`](output/inspect-binaries-main.txt)):
  - class definitions `.__C__<class>` for their driver, connection and result classes;
    each holds all slots with their prototypes, those inherited from DBI's classes included;
    each also holds the whole superclass chain with distances, `DBIConnection` at 1 and `DBIObject` at 2 "by DBIConnection";
  - method tables `.__T__<generic>:DBI` with their methods for DBI's generics, 34 for RSQLite and 29 for duckdb;
  - RSQLite's own generics `dbBeginTransaction()`, `dbGetPreparedQuery()` and `dbSendPreparedQuery()`, and no generic of DBI's.
    Both binaries were installed against an S4 DBI, so no local generic replaces one of DBI's.
- R does not refresh them ([`output/inspect-binaries-s7v.txt`](output/inspect-binaries-s7v.txt)).
  With `s7v`, `DBIConnection` has the slots `.dbi`, `_S7_class` and `_S7_version`.
  `getClass("SQLiteConnection")` and `getClass("duckdb_connection")` still have the slots and superclasses as installed.
  Loading gives no warning or message, also with `_R_METHODS_SHOW_CHECKSUBCLASSES=true`.
  The binaries' connections have no slot `.dbi` and are no S7 objects for `prop()` ([`output/probe-dbi-s7m.txt`](output/probe-dbi-s7m.txt)).
  `is()`, `S7_inherits()` and `validObject()` pass for them.
- The two tiny packages show the same without DBI ([`output/class-refresh.txt`](output/class-refresh.txt)).
  Loaded with `pkgA` 2.0, `B` has neither the new slot nor the new superclass.
  `new()` in `pkgB` makes objects without the slot, and `extends("B", "Base")` is `FALSE`.
  A method for `Base` is not found for them, and `validObject()` passes.
  The methods package caches a namespace's class definitions as stored when the namespace loads (`methods:::.cacheClass()`).
  It updates subclasses of another package only in `methods:::.checkSubclasses()`, which runs when a superclass relation is added.
  That never ran here.
- A hook for `pkgB`'s `onLoad` event, set in `pkgA`'s `.onLoad`, replaces the cached definition of `B`.
  It calls `setClass()` for `B` in a new environment with `package = "pkgB"`.
  It passes `B`'s own slots and prototype and its direct superclasses.
  The namespace's copy stays as installed, as the namespace is sealed by then.
  After that, `getClass("B")` has the new slot and superclass.
  `new()` in `pkgB` makes objects with the new slot and its prototype.
  `is(b, "Base")` and `extends("B", "Base")` are `TRUE`, the method for `Base` is found, and `validObject()` passes.
- `s7mr` does the same for all classes of RSQLite and duckdb that extend `DBIObject`
  ([`output/probe-dbi-s7mr.txt`](output/probe-dbi-s7mr.txt)).
  New connections of both binaries have the slots `.dbi`, `_S7_class` and `_S7_version`.
  `con@.dbi` and `prop(con, ".dbi")` return `list()`, and `con@.dbi <- list(a = 1)` works.
  `is()`, `S7_inherits()`, `validObject()` and `dbGetQuery()` work.
  `prop(con, ".dbi") <- list(a = 1)` fails S7's validation with "Underlying data is corrupt".
  So does it on a fresh `setClass("LocalConnection", contains = "DBIConnection")` with `s7m`.
  This comes with S4 subclasses of S7 classes, not with the refresh.
  RSQLite's test suite passes as with `main` ([`output/tests-rsqlite-s7mr.txt`](output/tests-rsqlite-s7mr.txt)).
  [`output/inspect-binaries-s7mr.txt`](output/inspect-binaries-s7mr.txt) shows the refreshed definitions.
- The hook needs the package's name before the package loads.
  `packageEvent()` takes one name, and `s7mr` names RSQLite and duckdb.
  Objects created before the refresh, or saved and read back, keep the old layout.

### Refusing a stale backend on purpose

- With `stamp` and `stampi`, `DBIObject` has a slot `.dbi_abi` with prototype `2L` ([`output/dbi-stamp.diff`](output/dbi-stamp.diff)).
  With `s7stamp`, it has an S7 property `.dbi_abi` with default `2L` ([`output/dbi-s7stamp.diff`](output/dbi-s7stamp.diff)).
  A backend installed from source copies it into its class definitions.
  An S4 class gets it as a slot with its prototype, an S7 class in its properties.
  An S7 class keeps its parents' properties as at installation, as an S4 class keeps their slots.
  The binaries, installed against an older DBI, lack it ([`output/stale.txt`](output/stale.txt)).
- With `stamp`, `dbConnect()` on the driver of either binary stops before dispatching.
  It signals one error of class `DBI_stale_backend` without a call, naming the package and saying to reinstall it.
  The driver exists, no connection is made.
  With `stampi`, an `initialize()` method for `DBIObject` stops already at `RSQLite::SQLite()` and `duckdb::duckdb()`.
- With `s7stamp`, the same error stops the two binaries, `probebackend` installed against `main`, and `probes7` installed against `s7m`.
  `probebackend` and `probes7`, each installed against `s7stamp`, connect and query, and their connections have `.dbi_abi` 2.
- `probebackend`, installed from source against `stamp`, passes `R CMD check` with status OK.
  It connects and queries with `stamp` and `stampi`.
- An S4 class that does not extend `DBIObject` gets the usual error for a missing method, not the check's error.
- The escape hatch is `options(DBI.stale_backend = "warn")` or the environment variable `R_DBI_STALE_BACKEND=warn`.
  It gives the same text as a warning, once per class and session, and the binaries then work.
  `"none"` skips the check.
- The check takes 2.6 µs once a class has passed, against 0.15 µs for an empty function.
  A `dbConnect()` with `probebackend` takes 49 µs with `main`, 61 µs with `stamp` and 74 µs with `s7stamp`.
  The `initialize()` method of `stampi` raises `probebackend::Probe()` from 4.7 µs to 69 µs.
  Every `new()` of a DBI class now runs it.

### Backends that define their classes and methods at load time

From [`output/load-time.txt`](output/load-time.txt) unless stated.

- `probeload` and `probes7load` freeze nothing of DBI's classes: their lazy-load databases hold no `.__C__` or `.__T__` entry.
  `probebackend` holds its three class definitions and eight method tables.
  `probes7` holds its three classes, nine method tables of DBI's generics and two of the methods package's.
  It also holds S4 definitions of DBI's classes `DBIObject`, `DBIDriver`, `DBIConnection` and `DBIResult`, with package "DBI".
  Registering its own classes with `S4_register()` put them there.
  `probes7load`'s namespace holds such a definition after loading, with DBI's current slots, `.dbi_abi` included with `s7stamp`.
- `probeload`, installed against `main` and loaded with `s7m`, makes connections with the slots `.dbi`, `_S7_class` and `_S7_version`.
  `con@.dbi`, `prop(con, ".dbi")` and `con@.dbi <- list(a = 1)` work, and so do `is()`, `S7_inherits()`, `validObject()` and `dbGetQuery()`.
  `prop<-` fails with "Underlying data is corrupt", as for any S4 subclass of an S7 class here.
  `probebackend`, installed against `main`, has none of these slots with `s7m`.
- Installed against `s7m` and loaded with `main`, `probeload` makes connections with `main`'s layout, without those slots.
- With `stamp` and `s7stamp`, `probeload`'s connections carry `.dbi_abi` 2, so the stale-backend check passes, as it does for `probes7load`.
  The check refuses `probebackend` and `probes7`, installed against older variants.
  This holds when no stale S7 backend was loaded before, as the next items show.
- Loading `probes7` replaces DBI's own `DBIConnection` in the methods package's class cache with its stale copy.
  [`output/load-more-break.txt`](output/load-more-break.txt) shows it in both load orders.
  With `s7stamp`, the cached definition then lacks `.dbi_abi`.
  Classes defined in `.onLoad` afterwards are completed against that copy.
  So `probeload` loaded after `probes7` is refused by the stale-backend check, while loaded before it, it passes.
  `probes7load` loaded after `probes7` fails in `dbGetQuery()` with "'length = 2' in coercion to 'logical(1)'".
  Its own `S4_register()` then adds a second definition of `DBIConnection`, with package "probes7load", next to the stale one.
  Loaded before `probes7`, `probes7load` works.
  A stale S4 backend at top level, `probebackend`, holds no copy of DBI's classes and changes nothing for `probeload`.
- `dbiDefineBackend()` puts DBI's own definitions back into the class cache before it runs the backend's definitions.
  It does so only where the cached definition differs from DBI's own in more than the superclasses and subclasses recorded in the cache.
  It keeps those, so it restores a stale copy's slots and prototype.
  The DBI variant `s7stamph` has it ([`load-more/define-backend.R`](load-more/define-backend.R)).
  With it, `probeloadh` and `probes7loadh`, the two load-time probes calling it from `.onLoad`, pass after `probes7`.
  Putting DBI's definitions back only later, before `dbConnect()`, does not help `probeload`: its classes are already completed.
  After `probeunion`, then `probeloadh`, even after `probes7` first, the cached `DBIConnection` keeps the union `ProbeDBIConnOrResult`
  and the subclass `ProbeUConnection` ([`output/load-more-restore.txt`](output/load-more-restore.txt)).
  The union's method is then found for `probeloadh`'s connection, as for `probeload`'s.
  In the order `probeunion`, `probes7`, `probeloadh`, loading the stale `probes7` already drops the union and the subclass from the cache.
  The helper has nothing to keep then, and the union's method is not found for `probeloadh`'s connection.
  That is a limit set by the stale backend, which the stamp check is meant to refuse.
  A stale copy can also differ only in its prototype, as when DBI raises its stamp.
  With `s7stamph3`, whose stamp is 3, and `probes7` installed against `s7stamp`, the helper restores the prototype, and `probeloadh` gets 3.
  Where the cache holds definitions of `DBIConnection` from several packages, a restore keeps only DBI's.
  S4 then notes on each first dispatch that another method "would also be valid", as a review found; no probe here covers it.
- A package with `importClassesFrom(probeload, ProbeLoadConnection)` and a subclass at top level installs and loads.
  The probe is in [`output/load-more-users.txt`](output/load-more-users.txt).
  `requireNamespace("probeload")` from its `.onLoad`, followed by a subclass defined there, works too.
  The top-level subclass freezes `.__C__UserTopConnection`, `.__C__DBIConnection` and `.__C__DBIObject` into the package.
  Under `s7m` its objects lack `.dbi`, while those of the load-time subclass have it.
  So a package that extends a load-time backend at top level freezes DBI's layout again, one level down.
- Class unions, a prototype, a validity method and an S3 class registered with `setOldClass()`, all defined in `.onLoad`, work.
  The probe is in [`output/load-more-unions.txt`](output/load-more-unions.txt).
  That covers a union with the backend's class and `NULL`, and a union of `DBIConnection` and `DBIResult`.
  The union of DBI's classes adds itself to the cached definition of `DBIConnection`, at load time as at top level.
  It does not reach the classes of the RSQLite binary for dispatch: `is()` is `TRUE`, but a method for the union is not found for them.
  The top-level version freezes its four classes and two method tables; the load-time version freezes none.
  Under `s7m`, only the load-time version's connection class has `.dbi`.
- `getMethod()` finds the load-time backends' methods: `existsMethod("dbIsValid", <connection class>)` is `TRUE` for all four.
  `dbIsValid()` took medians of 9.5 µs with `probebackend` and 12.3 µs with `probeload`, about 30 % more.
  The first run of `load-time.sh` gave 9.4 and 9.0 µs; the minimum times were 7.3 to 7.4 µs for both in both runs.
  It took 11.1 µs with `probes7` and 11.4 µs with `probes7load`.
- Loading costs more: medians of ten fresh processes, DBI and S7 loaded already, were 16 ms for `probebackend` and 25 ms for `probeload`.
  They were 47 ms for `probes7` and 102 ms for `probes7load`, for three classes and nine methods each.
- `R CMD check` passes with status OK for `probeload` against `main` and `s7m`.
  `exportClasses()` and `exportMethods()` in `NAMESPACE` work for classes and methods defined in `.onLoad`.
  `probes7load` gets one NOTE from loading its namespace with only base loaded.
  It warns "no generic function 'initialize' found", from S7 in `.onLoad`.
- Roxygen ([`output/load-more-roxygen.txt`](output/load-more-roxygen.txt)): `roxygenise()` fails on a source without `NAMESPACE`.
  It loads the package, `.onLoad` runs, and `setMethod()` finds no generic `dbConnect` without the imports.
  `roxygenise(load_code = "source")`, which does not run `.onLoad`, writes `NAMESPACE` and Rd files; a second `roxygenise()` then works.
  Roxygen sees only blocks at top level.
  Tags inside the function that `.onLoad` calls were merged into that function's block.
  So it exported the function itself, and `ProbeLoadDriver` and its `dbConnect()` method got no export.
  The merged tags also broke `@keywords`, which roxygen reports as "must be only 1 line long".
  The inner `@rdname` named the Rd file `ProbeLoadDriver-class.Rd`, which has no alias `ProbeLoadDriver-class`.
  The tags on that function's block, `@exportClass`, `@exportMethod` and `@aliases` written by hand, came through.
  `R CMD check` then passes with status OK.
  The class and method left out of `exportClasses()` and `exportMethods()` are not checked for documentation.
  The examples still connect.
- DBItest's getting-started, compliance, driver and connection tests ran against each probe.
  They give the same counts for each top-level probe and its load-time version.
  The counts are in [`output/load-more-dbitest.txt`](output/load-more-dbitest.txt).
  The S4 probes get 246 expectations, 26 failed and 3 tests with errors, under `main` and `s7m`.
  The S7 probes get 175 expectations, 12 failed and 9 tests with errors, under `s7m`.
  The failures come from what the probes do not implement, and the compliance tests treat both versions alike.
- Connections saved with `saveRDS()` under `main` and read under `s7m` keep their old attributes.
  For `probeload`, whose class now has the new slots, `validObject()` then fails with "slots in class definition but not in object".
  `dbGetQuery()` still works on them.
  For `probebackend`, whose class is frozen too, the object stays valid.
- odbc 1.7.2 from the Posit package manager ran with the SQLite ODBC driver ([`output/load-more-odbc.txt`](output/load-more-odbc.txt)).
  It defines its classes at top level, and the connection class `SQLite` keeps its installed slots under `s7m`.
  For a DBMS without a class of its own, `dbConnect()` calls `setClass(<DBMS name>, contains = "OdbcConnection", where = class_cache)`.
  That class, made at run time with package ".GlobalEnv", gets DBI's current slots: `.dbi` under `s7m` and `.dbi_abi` under `stamp`.
  A first reading of odbc's source said otherwise; the run shows the completion walks up to DBI's cached classes.
  odbc's method for `dbQuoteIdentifier()` with `OdbcConnection` and `SQL`, taken with `getMethod()` from DBI at installation, still works.
  It is DBI's current method under all variants, as the variants do not change it.
  With `stamp` and `s7stamp`, the stale-backend check refuses odbc's driver; with `R_DBI_STALE_BACKEND=none`, odbc works.

### Who would rebuild stale binaries

Read from the sources on 2026-11-29; not measured.

- The [CRAN Repository Policy](https://cran.r-project.org/web/packages/policies.html) speaks of Windows and macOS binaries.
  They "are made automatically by batch jobs".
  It also says that an update that changes a package's API is preceded by contacting the maintainers of affected packages.
  They get "at least 2 weeks, ideally more".
  The [ReadMe of the Windows binaries](https://cran.r-project.org/bin/windows/contrib/4.5/ReadMe)
  says they appear "about 1-3 days after the sources have been published".
  Neither says whether a package's binaries are rebuilt when a dependency changes.
- [Posit Package Manager's documentation](https://docs.posit.co/rspm/admin/serving-binaries.html) describes an update of a package.
  Posit then "also rebuilds any dependent packages that use `LinkingTo`".
  RSQLite has DBI in `Imports` and links to cpp11 only; duckdb has DBI in `Depends` and links to nothing
  ([`output/inspect-binaries-main.txt`](output/inspect-binaries-main.txt)).
  So by this rule an update of DBI rebuilds neither.
- Unverified, as stat.ethz.ch could not be reached from this session and the summaries come from a web search:
  - posts on r-devel ([2020-03](https://stat.ethz.ch/pipermail/r-devel/2020-March/079198.html))
    and r-package-devel ([2022-Q4](https://stat.ethz.ch/pipermail/r-package-devel/2022q4/008576.html))
    say CRAN rebuilds Windows binaries of reverse dependencies and has not done so for macOS;
  - a thread on r-sig-mac ([2023-09](https://stat.ethz.ch/pipermail/r-sig-mac/2023-September/014857.html))
    asks for rebuilds when a `LinkingTo` dependency changes;
  - a report on the R developer blog describes a planned versioning of rebuilt binaries; fetching it returned HTTP 503:
    <https://svn.r-project.org/R-dev-web/trunk/Blog2/content/post/2026-06-17-STF-project-milestone-2.Rmd>.
- For r-universe, two web searches for how it rebuilds packages when a dependency is updated found no documentation page on it.
  docs.r-universe.dev itself was not read.
- Analysis, not measured: a source install against the new DBI has fresh class definitions.
  So `R CMD check` of a backend's unchanged source passes, as for `probebackend` against `stamp`.
  Reverse-dependency checks, which install from source, would then not see the break.
  In the cases measured here, only installations made before the new DBI break.
  Forcing new releases would need a break in the backends' source.
  For example, DBI could require each backend to declare the DBI version it was written for.
  Installation or `dbConnect()` would then fail without it.
  That is an API change in the sense of CRAN's policy, with notice to every backend's maintainer.

## Conclusion

S7 methods for DBI's generics reach the speed of S4 dispatch on S4 backend objects when `method<-` also registers them with S4.
That works for classes S4 knows, and `getMethod()` and the other S4 tools then find them too.
The price is that S4's rules choose among those methods.
They differ from S7's for multiple dispatch, for S3 classes such as data frames, and for S4 methods of less specific classes.
So `method()` and `method_explain()` can name another method than the one called.
Dispatch in C without registering with S4 brings S7 dispatch down to about 2.6 µs, still about three times S4 dispatch.
DBI can register these methods in `.onLoad` instead of at top level with the same results.
Backend binaries, S4 and S7 alike, keep the class definitions of the DBI they were installed against, and R does not refresh them.
DBI can refresh them from a hook for each named backend's load, which makes a new slot such as `.dbi` reach old binaries' connections.
DBI can instead refuse them with a clear error that a stamp in `DBIObject` makes detectable.
In the cases measured, that refuses installations made before the new DBI and lets source installs against it pass.

A backend escapes the freezing of its own classes and methods by defining them in `.onLoad`, from the release that does so on.
Its connections then follow DBI's current classes without reinstalling, S4 and S7 alike, in the cases measured.
That holds only if no stale backend that holds copies of DBI's classes, such as an S7 backend at top level, was loaded before it.
Such a backend replaces DBI's own definitions in the class cache, and the load-time backend then completes against the stale copy.
A helper that puts DBI's definitions back before the backend defines its classes prevents that.
Packages that extend a load-time backend's classes at top level freeze DBI's layout again.
The costs are about 9 ms of loading for the S4 probe and 55 ms for the S7 probe, and a NOTE for the S7 probe.
Roxygen needs `load_code = "source"` for a first run and does not see tags inside the function that `.onLoad` calls.
Also, saved objects turn invalid when DBI's layout changes.
Backends that stay at top level are unaffected, so DBI's own move does not depend on it.
A load-time backend passes the stale-backend check whenever it completes against DBI's own definitions, as it is current.
So the check would catch only backends that stay at top level.
For [#794](https://github.com/r-dbi/DBI/pull/794), `.dbi` reaches the connections of load-time backends without reinstalling.
Backends at top level still need a refresh hook or a new installation.

DBI could offer the pattern as a helper.
The variant `s7stamph` has it ([`load-more/define-backend.R`](load-more/define-backend.R)):

```r
# In DBI
dbiDefineBackend <- function(define, where = topenv(parent.frame())) {
  restore_dbi_classes() # DBI's own slots back into the class cache where a stale copy replaced them
  define(where)
  invisible()
}

# In a backend
.onLoad <- function(libname, pkgname) {
  DBI::dbiDefineBackend(define_classes_and_methods)
}
```

A check for copies of DBI's classes in the backend's own namespace would not help: `S4_register()` puts them into current S7 backends too.
The harmful copies sit in stale backends at top level, which never call the helper.
What the helper can check is whether the cached definition of `DBIConnection` has DBI's own slots, and restore them when it has not.

## Not tested

- Generics of DBI other than the three, and DBI's other methods.
- Roxygen with methods registered in `.onLoad`: the variants edit `NAMESPACE`, and the Rd files are those of `main`.
- `R CMD check` of DBI with tests and vignettes, and of `probes7` against `s7m`.
- The test suite of duckdb, and those of DBI and RSQLite with `stamp`, `stampi` and `s7stamp`.
- Backends other than RSQLite, duckdb, `probebackend` and `probes7`, such as odbc, and odbc's use of `getMethod()` in particular.
- Keeping S7's rules while dispatching at S4 speed, for example by caching S7's choice in S4's table of inherited methods.
- Registering S4 copies only where S4 and S7 choose alike, such as single dispatch on S4 classes.
- `setOldClass()` or `setClassUnion()` for a class after its S7 methods, which S7 does not see; only the `setOldClass()` case was probed.
- `S4_register()` from a sealed namespace, where the S4 copies cannot be registered.
- A refresh hook for backends DBI does not name, for example from DBI's reverse dependencies among installed packages.
  Also refreshing at `dbConnect()` instead, and objects saved with an old layout.
- A stamp check when a backend's namespace loads.
- A load-time S7 backend that registers its classes without copying DBI's classes into its namespace.
- A DBI-side defense without the helper, for example DBI restoring its class definitions from a hook on every package's load.
  R offers no such hook for packages DBI does not name.
- The helper's restore with other kinds of changes to the cached definitions than a union and a subclass, such as `setIs()`.
- Roxygen tags for classes and methods defined in `.onLoad` placed elsewhere than on the defining function, such as on `NULL`.
- odbc with a real database server, its own test suite, and odbc installed from source against the S7 variants.
- A redefined S4 class in a running session, which the cache in C does not notice unless the class table's entry changes.
- Older R versions, and platforms other than Linux.

## Replicating

```sh
[BACKENDS=<library>] experiments/2026-11-29-s7-s4-dispatch/run-all.sh <DBI checkout>
```

`run-all.sh` keeps libraries, sources and logs in `$WORK`, by default `${TMPDIR:-/tmp}/s7-s4-dispatch`.
It expects the RSQLite and duckdb binaries, DBItest, testthat and bench in the default library or in `BACKENDS`.
The recorded run had them in `$WORK/lib/backends`, and other binaries can change the results.
The recorded output names that library `$BACKENDS`.
It downloads the source tarballs of S7 1.0.0 and RSQLite 3.54.1 from CRAN.
It takes about 35 minutes.
The recorded output replaces the work directory by `$WORK`, the default R library by `<R library>`, and the home directory by `~`.
It also drops the lines that start with `ℹ` or `This persists`, and those with `duckdb is storing`.
duckdb prints them about its storage path.
