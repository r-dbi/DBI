# A release process for DBI 2.0.0: backends that define their classes when they load

*What it measures:*
whether DBI can move its backends to defining their classes and methods when they load, refuse the others in DBI 2.0.0,
and change its own classes afterwards without anyone reinstalling a backend.
Five experiments:
converting a real backend (E1), a codemod and its success on CRAN's backends (E2), the deliberate break (E3),
changing DBI's classes after 2.0.0 (E4), and how fast the affected packages release on CRAN (E5).
The section "Release process (sketch)" builds on them, and "Remaining limitations" lists what they leave open.

*When and on what:*
2026-11-30 and 2026-12-01, R 4.5.3 on Linux x86_64 (Ubuntu 24.04), methods 4.5.3.
DBI 1.3.0.9018 from the checkout of [#807](https://github.com/r-dbi/DBI/pull/807), whose files outside `experiments/` match `225cff5`
except for `.Rbuildignore`.
The vendored, adapted S7 of [`2026-11-29-s7-vendored/`](../2026-11-29-s7-vendored/README.md) with the patch `S7-s4-dispatch.diff`
of [`2026-11-29-s7-s4-dispatch/`](../2026-11-29-s7-s4-dispatch/README.md), installed as S7 1.0.0.9000 (`S7m`).
RSQLite 3.54.1 from its CRAN source, and the CRAN sources of the 35 packages in [`e2-packages.txt`](e2-packages.txt).
DBItest 1.9.0, testthat 3.3.2, roxygen2 8.1.1, bench 1.1.4; other dependencies as binaries from the Posit package manager.
The Ubuntu packages `libpq-dev`, `libmariadb-dev`, `unixodbc-dev`, `odbcinst` and `libsqliteodbc` were installed with `apt-get` for E2,
and `libudunits2-0`, `libgdal34t64`, `libgeos-c1t64` and `libproj25` for the binary of sf.
[`output/versions.txt`](output/versions.txt) and [`output/build.txt`](output/build.txt) have the versions as the run saw them.

*What it supports:*
the release process sketched in [#807](https://github.com/r-dbi/DBI/pull/807), stacked on [#804](https://github.com/r-dbi/DBI/pull/804).
DBI has no handbook, so no leaf cites this record yet.

## The DBI candidates

[`build-dbi2.R`](build-dbi2.R) builds each into a library of its own, from the sources that [`build.sh`](build.sh) prepares:

- `main`: DBI as on `main`, S4 classes, built by `build-dbi.R` of [`2026-11-29-s7-vendored/`](../2026-11-29-s7-vendored/README.md).
- `v2`, the 2.0.0 candidate: `main` as version 2.0.0, plus [`backend-check.R`](backend-check.R)
  and `dbiDefineBackend()` from [`load-more/define-backend.R`](../2026-11-29-s7-s4-dispatch/load-more/define-backend.R) of #804,
  in its merged version, which restores DBI's class definitions only where they differ from DBI's own.
  - A package conforms when its installed lazy-load database holds no class definition (`.__C__`) that extends DBI's classes,
    and no copy of DBI's classes.
    Such entries are what `R CMD INSTALL` freezes from top-level `setClass()` and the like, so a fresh source install of such a package fails too.
  - `dbConnect()` checks every namespace loaded since its last call, once `drv` is evaluated; `dbDriver()` does the same after finding the driver.
    A package that does not conform stops the call with one error of class `DBI_frozen_backend`.
    It names the package and its classes and points to a migration guide.
    The guide's address, `https://dbi.r-dbi.org/articles/backend-load-time.html`, is a placeholder: the guide does not exist yet.
  - `options(DBI.backend_check = "warn")` or the environment variable `R_DBI_BACKEND_CHECK=warn` turns the error into a warning,
    once per package and session; `"none"` skips the check.
- 2.1.0 and 2.2.0 variants of `v2`, for E4:
  `v21add` gives `DBIObject` a slot `.dbi_ver` with prototype `1L`;
  `v21super` puts a new virtual class `DBIClosable` between `DBIObject` and `DBIConnection`, with a generic `dbIsClosable()` and a method for it;
  `v22default` changes the prototype of `.dbi_ver` to `2L`, `v22rename` renames it to `.dbi_rev`, and `v22remove` removes it, each from `v21add`.
- `v2s7` and its variants `v21s7add`, `v21s7super`, `v22s7default`, `v22s7rename` and `v22s7remove`: the same for DBI with S7 classes.
  They start from `s7m` of #804, whose `DBIConnection` already has the S7 property `.dbi`, and change S7 properties and parents instead of slots.

## Method

- E1, [`e1-rsqlite.sh`](e1-rsqlite.sh): RSQLite 3.54.1 as on CRAN (`top`) and converted with the codemod (`conv`).
  Each is installed against `main` and `v2` and loaded with each.
  [`probe-rsqlite.R`](probe-rsqlite.R) connects and queries, and [`frozen.R`](frozen.R) lists what each installation froze.
  RSQLite's test suite, which includes DBItest, runs with `NOT_CRAN=true`
  through [`run-tests.R`](../2026-11-29-s7/run-tests.R) of the first record.
  Load time of ten fresh processes uses [`load-time.R`](../2026-11-29-s7-s4-dispatch/load-time.R) of #804,
  and [`bench-rsqlite.R`](bench-rsqlite.R) times dispatch in three interleaved rounds.
  `R CMD check --no-manual --ignore-vignettes` runs both sources against `main` and `v2`.
  `roxygen2::roxygenise(load_code = "installed")` runs on both sources, and the outputs are compared.
- E2, [`codemod.R`](codemod.R) and [`e2-survey.sh`](e2-survey.sh): the codemod on the 35 packages of [`e2-packages.txt`](e2-packages.txt).
  They are the packages whose classes extend DBI's classes in a parse-only survey of CRAN's reverse dependencies of DBI on 2026-11-29.
  Each package's CRAN source is installed as is against `main`, and converted against `v2`.
  [`e2-probe.R`](e2-probe.R) loads each installation under `v21add`, the converted one also under `v2`.
  It reports what the installation froze, whether the package's classes have DBI's new slot, and what the backend check says.
  Test suites that use testthat run as on CRAN, with `NOT_CRAN=false`, so that tests that need a server or credentials skip;
  the source as is runs with `main`, the converted source with `v2`.
  [`e2-deps.R`](e2-deps.R) installs the dependencies, hard and suggested, as binaries.
- E3, [`e3-break.sh`](e3-break.sh):
  [`e3-when.R`](e3-when.R) shows what a session has loaded when DBI's `.onLoad` runs for a backend's import,
  what finding DBI's reverse dependencies among the installed packages costs, and what the check costs.
  [`e3-trap.R`](e3-trap.R) loads, under `v2` and `v21add`, the package [`extsqlite/`](extsqlite/),
  which extends RSQLite's connection class at top level, as several packages on CRAN extend a backend's class.
  It loads it together with RSQLite converted and with `probebackend` of the first record converted by the codemod, in both orders.
  [`e3-users.R`](e3-users.R) runs sf, pool and dbplyr with RSQLite under `main`, `v2` and `v21add`.
- E4, [`e4-change.sh`](e4-change.sh): RSQLite converted and installed against `v2`, under each S4 variant and each S7 variant.
  The S7 backend `probes7` of [`2026-11-29-s7-vendored/`](../2026-11-29-s7-vendored/README.md) runs converted by the codemod and as is,
  installed against `v2s7`, under each S7 variant.
  [`e4-probe.R`](e4-probe.R) shows the slots or properties of new drivers and connections, their validity, a query,
  and objects saved with `saveRDS()` under one version and read under the next.
  [`e4-cache.R`](e4-cache.R) lists the definitions of DBI's classes in the class cache.
  RSQLite's test suite runs under four S4 variants and two S7 variants, and load time is measured as in E1.
- E5, [`e5-cran.R`](e5-cran.R): `tools::CRAN_package_db()` for the current releases of the 35 packages,
  and the CRAN archive listing for earlier ones.
  It prints the `URL` and `BugReports` fields of the seven packages "we" maintain, and no maintainer fields.
  It also prints the sentences of the [CRAN Repository Policy](https://cran.r-project.org/web/packages/policies.html)
  on changes that affect other packages.

[`run-all.sh`](run-all.sh) runs all of them and writes [`output/`](output/).

### The codemod

[`codemod.R`](codemod.R) reads a package's `R/` files in collation order with `parse()` and never evaluates them.
It moves each top-level expression that calls `setClass()`, `setClassUnion()`, `setRefClass()`, `setValidity()`, `setOldClass()`,
`setGeneric()`, `setMethod()`, `setReplaceMethod()`, `setAs()`, `new_class()`, `S4_register()` or `method<-` outside a function literal
into a function `.dbi_define_classes_and_methods(where)` in a new file `R/zzz-dbi-define.R`.

- An assignment `X <- setClass(...)` becomes `assign("X", setClass(...), envir = where)`, and `X <- NULL` stays at top level.
- `S4_register()` gets `env = where`, as it defines its S4 class in its caller's environment.
- Top-level expressions that query classes or methods, such as `getMethod()` or `new()`, move too and are flagged.
- A moved expression's roxygen block stays at top level, on `NULL`, with the tags roxygen would have derived from the call:
  `@name`, `@docType class`, `@exportClass`, `@exportMethod`, `@export <name>`, and `@usage` built from the method's formals.
- `.onLoad`, existing or added, first calls `.dbi_define()`.
  It calls `DBI::dbiDefineBackend()` where the installed DBI exports it, and the define function directly otherwise,
  so that the converted package works with DBI 1.x as well.
- It flags patterns it cannot handle: a moved expression sharing a line with another, `setRefClass()`, platform-specific `R/` subdirectories,
  definitions inside functions, which run at run time, and methods whose definition it cannot find for `@usage`.

## Findings

### E1: RSQLite converted

- The codemod moves 51 expressions from 72 files, each with a roxygen block, and flags nothing ([`output/e1-codemod.txt`](output/e1-codemod.txt)).
  The diff touches 54 files, adds 402 lines and removes 132 ([`output/e1-rsqlite.diff`](output/e1-rsqlite.diff)).
  150 of the added lines are the new `R/zzz-dbi-define.R`; most of the rest replace a `setMethod()` call by its roxygen tags on `NULL`.
- The installation as is freezes 3 class definitions and 38 method tables; the converted one freezes none
  ([`output/e1-probe.txt`](output/e1-probe.txt)).
- The converted RSQLite, installed against `main` or `v2`, connects and queries when loaded with either.
  The source as is, installed against `main` or freshly from source against `v2`, is refused by `v2` in `dbConnect()`.
  With `R_DBI_BACKEND_CHECK=warn` or `none`, it works.
- RSQLite's test suite gives 881 tests, 0 failures, 63 skipped and 10707 passed expectations
  for the source as is with `main`, and for the converted source in all four combinations of `main` and `v2`
  (`output/e1-tests-*.txt`).
  The source as is, installed against `v2`, gives 186 errors in 218 tests with `v2`, and the same counts as `main` with `R_DBI_BACKEND_CHECK=none`.
- `R CMD check` gives status OK for the converted source against `main` and `v2`, and for the source as is against `main`.
  The source as is against `v2` gives 2 errors, in the examples and in the tests, both from the backend check
  (`output/e1-check-*.txt`).
- Loading takes longer, medians of ten fresh processes with DBI loaded already ([`output/e1-timing.txt`](output/e1-timing.txt)):
  227 ms for RSQLite as is with `main`, 271 ms converted with `main`, 274 ms converted with `v2`,
  and 268 ms converted and installed against `v2`, loaded with `main`.
  So defining the classes and the 51 methods at load time adds about 45 ms, a fifth of RSQLite's load time.
- Dispatch does not change, medians in three interleaved rounds of RSQLite as is with `main`, converted with `v2` and converted with `main`:
  `dbIsValid()` took 9.5 to 9.9 µs, apart from two rounds of 14 and 15.6 µs for converted with `v2`;
  `dbGetQuery()` on a ten-row table 200 to 238 µs, and `dbConnect()` with `dbDisconnect()` 0.96 to 1.04 ms, with no consistent order.
- Roxygen ([`output/e1-roxygen.txt`](output/e1-roxygen.txt)): on the source as is and on the converted source, `NAMESPACE` comes out the same.
  `man/` differs in one file: the usage of two methods lacks the defaults that the generics, `isSQLKeyword()` and `make.db.names()`, supply.
  `setMethod()` adds them to the method; the codemod sees only the formals of the function it is given.

### E2: the codemod on CRAN's backends

E2-FINDINGS

### E3: the deliberate break

- When to check ([`output/e3-when.txt`](output/e3-when.txt)):
  - DBI's `.onLoad` runs while the backend that imports it is still loading.
    At that moment `loadedNamespaces()` lists RSQLite, but its code and classes are not there yet, so a check at DBI's load sees nothing to check.
  - R calls a hook on a package's load only for a package named in advance, with `setHook(packageEvent(<name>, "onLoad"))`.
    Finding the names among the installed packages, with `installed.packages()` over 299 packages, took 0.43 s in a fresh process
    and 0.06 s in a second one, once the file cache was warm; 6 of them import DBI.
    The backends that convert call `dbiDefineBackend()` from their `.onLoad`, which is such a hook for them, but not for those that do not convert.
  - So `v2` checks in `dbConnect()` and `dbDriver()`.
    A first version checked in `dbConnect()` before evaluating `drv`.
    `dbConnect(RSQLite::SQLite())` then loaded RSQLite only after the check and connected; that run is not kept.
    `v2` forces `drv` first.
    `library(RSQLite)` followed by `dbDriver("SQLite")` is refused too.
  - A check in `new()`, through an `initialize()` method for `DBIObject`, raised `new()` from 4.7 µs to 69 µs in #804; it was not tried again.
- The check's cost: its first call, with 43 namespaces loaded, took 22 ms, as it reads the index of every lazy-load database once.
  Afterwards, while no namespace is loaded, it takes 4.8 µs, and 1.7 µs with `DBI.backend_check = "none"`, against 0.2 µs for an empty function.
- Unlike the version stamp of #804, which a source install against the new DBI passes, the check refuses the CRAN source of RSQLite
  installed against `v2`, and `R CMD check` of that source fails (E1).
  CRAN's reverse-dependency checks install from source, so they would see every package that does not convert.
- The load-order trap ([`output/e3-trap.txt`](output/e3-trap.txt)):
  - `extsqlite`, which extends RSQLite's connection class at top level, freezes its class and copies of `DBIConnection` and `DBIObject`.
    Under `v21add`, loading it replaces DBI's own `DBIConnection` in the class cache with its copy without `.dbi_ver`.
  - `probebackend`, converted and loaded afterwards, still gets `.dbi_ver`: `dbiDefineBackend()` restores DBI's definition before it defines.
    Loaded before `extsqlite`, it gets it too.
    RSQLite, converted, loads before `extsqlite` as its import, and gets it as well.
    `extsqlite`'s own class keeps RSQLite's layout from its installation, without `.dbi_ver`.
  - With `extsqlite` loaded, every `dbConnect()` is refused with the error naming `extsqlite`, also for RSQLite and `probebackend`.
    With `R_DBI_BACKEND_CHECK=warn`, the first `dbConnect()` warns once, naming `extsqlite`, and all three connect.
- Packages that are no backends ([`output/e3-users.txt`](output/e3-users.txt)):
  sf 1.1.3, pool 1.0.5 and dbplyr 2.6.0 freeze no class that extends DBI's.
  sf and pool freeze method tables for DBI's generics or their own with DBI's classes in the signature, which refer to classes by name.
  With RSQLite converted, sf's `st_write()` through a connection, a query through a pool and dbplyr's `collect()` work under `main`, `v2` and `v21add`,
  and the check passes.
  The survey found methods for DBI's classes, and no class extending them, also in biglm, biglmm, dbMatrix, dbProject and SCDB, not run here.
  Packages that extend a backend's class, such as Andromeda, FeatureExtraction, basedosdados, rangeMapper and RGreenplum, need converting (E2).

### E4: changing DBI's classes after 2.0.0

From [`output/e4-s4.txt`](output/e4-s4.txt) and [`output/e4-s7.txt`](output/e4-s7.txt) unless stated.

- RSQLite converted, installed once against `v2`, follows each S4 variant without reinstalling.
  New drivers and connections have `.dbi_ver` 1 under `v21add`, 2 under `v22default`, `.dbi_rev` under `v22rename`,
  and no such slot under `v22remove`; they are valid and query.
  Under `v21super`, `is(con, "DBIClosable")` and `dbIsClosable(con)` are `TRUE`.
- RSQLite's test suite gives the same counts as in E1 under `v21add`, `v21super`, `v22rename` and `v22remove`,
  and under `v2s7` and `v21s7add`, which make DBI's classes S7 classes (`output/e4-tests-*.txt`).
  So DBI could move its classes to S7 in a 2.x release without reinstalling converted S4 backends.
  Under the S7 variants, RSQLite's connections get the S7 property `.dbi` and the S4 slots `_S7_class` and `_S7_version`,
  and `.dbi_ver` under `v21s7add`.
- RSQLite as is, installed against `main`, with `R_DBI_BACKEND_CHECK=none`, does not follow:
  under `v21add` its objects have no `.dbi_ver`, and under `v21super` `is(con, "DBIClosable")` is `FALSE`
  and `dbIsClosable()` finds no method.
- Objects saved with `saveRDS()` keep the layout of their version.
  Read under a version that adds or renames a slot, a driver or connection fails `validObject()` with "slots in class definition but not in object",
  and the new slot cannot be read.
  `dbConnect()` with such a driver still works.
  Read under a version that changes only a default or removes the slot, they stay valid.
  A connection read back is not valid as a connection, as its pointer is gone, whatever the version.
- `probes7`, converted, installed against `v2s7`, follows `v21s7add`, `v22s7default`, `v22s7rename` and `v22s7remove`.
  `probes7` as is is refused by the check under `v2s7` and `v21s7add`; with `R_DBI_BACKEND_CHECK=none` it works but lacks `.dbi_ver`.
- Under `v21s7super`, `dbGetQuery()` on the converted `probes7` fails with "'length = 2' in coercion to 'logical(1)'" in S4 method selection.
  The class cache then holds two definitions of `DBIConnection`, from DBI and from `probes7`:
  `S4_register()` in `probes7` copies the new parent chain into the backend's namespace with the backend as package.
  Under `v21s7add` there is one definition.
  RSQLite, an S4 backend, is not affected.
- Objects of `probes7` saved under `v21s7add` and read under the 2.2.0 variants keep `.dbi_ver` 1 and stay valid, even where it was renamed or removed,
  and their driver still connects:
  an S7 object carries its class, as saved, in its `S7_class` attribute.
- Load time ([`output/e4-load-time.txt`](output/e4-load-time.txt)), medians of ten fresh processes:
  RSQLite converted took 262 ms with `v2`, 258 ms with `v21add` and 274 ms with `v21s7add`;
  `probes7` took 46 ms as is and 120 ms converted, with `v2s7` and `v21s7add` alike.

### E5: how fast the affected packages release

From [`output/e5-cran.txt`](output/e5-cran.txt), as of 2026-11-30.

- The `URL` and `BugReports` fields of RSQLite, RPostgres, RMariaDB, odbc, bigrquery and adbi point to the r-dbi organization on GitHub,
  and those of duckdb to duckdb/duckdb-r.
- 34 of the 35 packages are on CRAN now; RPresto is not.
- Release gaps in the five years before 2026-11-30, median per package and then the median over packages:
  146 days for all 34, 178 days for our seven, 144 days for the other 27.
  RSQLite (34 days) and duckdb (24 days) release often; RPostgres, RMariaDB, bigrquery and adbi about every 180 to 240 days.
- Six packages released last more than three years ago: RODBCDBI (2016), RGreenplum (2018), sergeant (2021), RJDBC and rangeMapper (2022) and ckanr (2023).
- Averaged over windows ending every 30 days in the last five years, the share of the 34 packages with at least one release within the window was
  12 % for 4 weeks, 21 % for 8 weeks, 29 % for 13 weeks, 44 % for 26 weeks and 60 % for 52 weeks.
  So a notice of a quarter would see about a third of the packages release without being asked.
- The CRAN Repository Policy, revision 6985, says:
  "If an update will change the package's API and hence affect packages depending on it,
  it is expected that you will contact the maintainers of affected packages and suggest changes,
  and give them time (at least 2 weeks, ideally more) to prepare updates before submitting your updated package."
  Also: "Changes to CRAN packages causing significant disruption to other packages must be agreed with the CRAN maintainers well in advance of any publicity."

## Conclusion

CONCLUSION

## Release process (sketch)

Week 0 is the start of phase 1.
Each phase names its entry and exit criteria and the evidence behind them.
The weeks are a proposal, sized by E5; they are not measured.

- **Phase 0, before week 0: tooling.**
  - Entry: this record.
  - Work: publish the codemod, for example as a function in DBItest or as a script in DBI's repository, with a migration guide.
    Release DBI 1.4.0 with `dbiDefineBackend()` and the check, off by default, so that maintainers and reverse-dependency checks can turn it on.
    Add a DBItest test that fails when the backend under test froze a class that extends DBI's.
  - Exit: DBI 1.4.0 on CRAN.
  - Evidence: converted packages call `dbiDefineBackend()` only where DBI exports it, and work with DBI 1.x without it (E1, E2).
    So no backend has to wait for 1.4.0, but only `dbiDefineBackend()` protects against the load-order trap (E3).
- **Phase 1, weeks 0 to 12: our backends.**
  RSQLite, RPostgres, RMariaDB, odbc, bigrquery and adbi, whose `URL` and `BugReports` point to the r-dbi organization, and duckdb (E5).
  - Entry: the codemod and the guide exist.
  - Work: run the codemod, review its flags and the roxygen output, and release each package.
  - Exit: all seven on CRAN, each freezing no class that extends DBI's, checked with `frozen.R`, with unchanged test results.
  - Evidence: RSQLite converted passes its tests, DBItest included, and `R CMD check` against DBI 1.x and the candidate (E1).
    E2 has the outcome for each of the seven.
    RPostgres, RMariaDB, bigrquery and adbi release about every 180 to 240 days (E5), so each needs a release for this alone.
- **Phase 2, weeks 4 to 24: the other packages.**
  The other backends of E2, and the packages that extend a backend's class: Andromeda, FeatureExtraction, basedosdados, rangeMapper and RGreenplum.
  - Entry: our backends converted, as these packages need them to pass under the candidate.
  - Work: from week 4, one issue or pull request per package with the codemod's output, and a list of their state.
    From week 8, a reverse-dependency check against the candidate with the check on, repeated every four weeks.
  - Exit: at least 16 weeks since the notice, well over CRAN's "at least 2 weeks, ideally more" (E5).
  - Evidence: the codemod's success rate and hand edits per package (E2).
    About 29 % of these packages release within any 13 weeks and 44 % within 26 weeks without being asked (E5).
    Six have not released for three years or more and will likely not convert.
- **Phase 3, about week 24: DBI 2.0.0.**
  - Entry: phase 1 done, phase 2's notice period over, and the break agreed with the CRAN maintainers in advance,
    as the policy asks for "significant disruption" (E5).
  - Work: submit DBI 2.0.0 with the check as an error.
  - Exit: DBI 2.0.0 on CRAN; CRAN asks the maintainers of failing packages to fix them, or archives them.
  - Evidence: the check refuses a fresh source install of an unconverted backend, and its `R CMD check` fails in the examples and tests (E1, E3).
    CRAN's reverse-dependency checks install from source, so they see every package that did not convert.
    Converted packages pass (E1, E2).
    The escape hatch lets users keep working with a stale package, at their own risk (E1, E3).
- **Phase 4, after 2.0.0: DBI changes its classes.**
  - Entry: DBI 2.0.0 on CRAN.
  - Work: from 2.1.0 on, add slots or properties, change defaults, add superclasses, or move the classes to S7, without asking backends to reinstall.
  - Evidence: RSQLite converted, installed against 2.0.0, follows all S4 changes and the move to S7 (E4).
    Saved objects of a changed layout need a migration path (E4), and an S7 backend breaks on a new S7 superclass until S7's registration with S4 is fixed (E4).

## Remaining limitations

Most severe first.
Each says whether an experiment showed it or it is analysis.

- **A stale package anywhere in the session stops every connection.**
  The check refuses all `dbConnect()` calls while any loaded package froze DBI's classes,
  including connections to converted backends that the stale package has nothing to do with (E3, shown).
  This makes the break visible and gives CRAN's checks something to fail on, but a user with one unmaintained package loses DBI altogether
  until they set the escape hatch.
  Relevance: high, for users of the six packages that have not released for three years (E5).
  Refusing only the stale package's own classes would be milder, but then its copies of DBI's classes would still poison the class cache (E3).
- **An S7 backend breaks when DBI adds an S7 superclass.**
  `S4_register()` in the backend copies DBI's parent chain into the backend's namespace, and with a new parent the class cache ends up
  with two definitions of `DBIConnection`, and S4 dispatch fails (E4, shown with the probe backend).
  Relevance: high once DBI moves to S7, low before: no S7 backend is on CRAN, and S4 backends are not affected.
  It needs a change to S7's registration with S4, or no new S7 superclasses in DBI.
- **Saved objects keep their layout.**
  S4 objects saved under one version fail `validObject()` and lack the new slot after a slot is added or renamed (E4, shown).
  Drivers read back still connect, and connections cannot be reused after `readRDS()` anyway.
  S7 objects carry their class and stay valid, but keep the old properties (E4, shown).
  Relevance: medium; DBI would need `updateObject()` methods, or slots that code reads with a default when they are missing.
- **Packages that extend a backend's class must convert too, and until they do, a converted backend gains nothing for their objects.**
  Their classes keep the layout of their installation (E3, E2, shown).
  Relevance: medium; five such packages are on CRAN (E2).
- **The check sees only packages that are loaded when `dbConnect()` or `dbDriver()` runs.**
  Objects read with `readRDS()` or made with `new()` before any connection, and packages loaded after the last connection, are not checked
  until the next call (analysis).
  Relevance: low; a connection is what a backend is used for.
- **Roxygen needs a hand edit where a generic supplies defaults.**
  The codemod writes `@usage` from the method's own formals; two of RSQLite's methods lose the defaults that their generics add (E1, shown).
  It cannot write `@usage` where the method is not a function literal or a top-level function, and leaves some blocks unchanged (E2, shown).
- **Loading takes longer.**
  RSQLite converted loads in about 45 ms more than as installed, and the S7 probe in about 75 ms more (E1, E4, shown).
  Dispatch is unchanged, and the check costs a few microseconds per connection after a first scan of about 22 ms (E1, E3, shown).
- **Frozen method tables stay.**
  Converted packages register their methods at load time, but packages that only add methods for DBI's classes, such as sf and pool,
  keep frozen method tables (E3, shown).
  They refer to DBI's classes by name, so changes to slots and superclasses do not matter (E4), but renaming a class or moving a generic to S7 would (analysis).
- **Tests that need a database server did not run** (E2), and CRAN's binaries for Windows and macOS were not tried.

## Not tested

- Backends against a real database server; tests that need one skip in E2.
- duckdb's own test suite, and the test suites that do not use testthat.
- `R CMD check` of the packages of E2, other than RSQLite.
- Roxygen on the packages of E2, other than RSQLite.
- A codemod mode that keeps the source as is and defers the definitions at run time, for example by local versions of `setClass()` and the like
  that queue their calls until `.onLoad`.
  It would leave roxygen untouched, but masks functions of the methods package.
- A check of DBItest that a backend freezes nothing, so that backends see the requirement in their own tests before DBI 2.0.0.
- Windows and macOS binaries built by CRAN, and other platforms and older R versions.
- An S7 backend that registers its classes with S4 without copying DBI's classes into its namespace, which the S7 superclass case would need.
- Classes that extend DBI's classes and are created at run time, as odbc does for each DBMS; #804 showed they complete against DBI's current classes.

## Replicating

```sh
experiments/2026-11-30-dbi2-release/run-all.sh <DBI checkout>
```

`run-all.sh` keeps libraries, sources and logs in `$WORK`, by default `${TMPDIR:-/tmp}/dbi2-release`.
It installs missing dependencies into `$WORK/lib/deps` and `$WORK/lib/e2deps`, from the default repositories,
and downloads the source tarballs of S7 1.0.0, RSQLite 3.54.1 and the packages of [`e2-packages.txt`](e2-packages.txt) from CRAN or its archive.
E2 needs the Ubuntu packages listed above; packages whose system libraries are missing fail to install and are recorded so.
It takes about RUNTIME.
The recorded output replaces the work directory by `$WORK`, the default R library by `<R library>`, and the home directory by `~`.
It also drops the lines that start with `ℹ` or `This persists`, and those with `duckdb is storing`.
