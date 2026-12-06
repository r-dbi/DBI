# A release process for DBI 2.0.0: backends that define their classes when they load

*What it measures:*
whether DBI can move its backends to defining their classes and methods when they load.
Also whether DBI 2.0.0 can then refuse the others, and change its own classes afterwards without anyone reinstalling a backend.
Five experiments: converting a real backend (E1), a codemod run on CRAN's backends (E2), and the deliberate break (E3).
Also changing DBI's classes after 2.0.0 (E4), and how fast the affected packages release on CRAN (E5).
The section "Release process (sketch)" builds on them, and "Remaining limitations" lists what they leave open.

*When and on what:*
2026-11-30 and 2026-12-01, R 4.5.3 on Linux x86_64 (Ubuntu 24.04), methods 4.5.3.
DBI 1.3.0.9018 from the checkout of [#807](https://github.com/r-dbi/DBI/pull/807).
Its files outside `experiments/` match `225cff5` except for `.Rbuildignore`.
The vendored, adapted S7 of [`2026-11-29-s7-vendored/`](../2026-11-29-s7-vendored/README.md) as S7 1.0.0.9000 (`S7m`).
It carries the patch `S7-s4-dispatch.diff` of [`2026-11-29-s7-s4-dispatch/`](../2026-11-29-s7-s4-dispatch/README.md).
RSQLite 3.54.1 from its CRAN source, and the CRAN sources of the 35 packages in [`e2-packages.txt`](e2-packages.txt).
DBItest 1.9.0, testthat 3.3.2, roxygen2 8.1.1, bench 1.1.4; other dependencies as binaries from the Posit package manager.
For E2, the Ubuntu packages `libpq-dev`, `libmariadb-dev`, `unixodbc-dev`, `odbcinst` and `libsqliteodbc` were installed with `apt-get`.
For the binary of sf, `libudunits2-0`, `libgdal34t64`, `libgeos-c1t64` and `libproj25` were.
[`output/versions.txt`](output/versions.txt) and [`output/build.txt`](output/build.txt) have the versions as the run saw them.

*What it supports:*
the release process sketched in [#807](https://github.com/r-dbi/DBI/pull/807), stacked on [#804](https://github.com/r-dbi/DBI/pull/804).
DBI has no handbook, so no leaf cites this record yet.

## The DBI candidates

[`build-dbi2.R`](build-dbi2.R) builds each into a library of its own, from the sources that [`build.sh`](build.sh) prepares:

- `main`: DBI as on `main`, S4 classes, built by `build-dbi.R` of [`2026-11-29-s7-vendored/`](../2026-11-29-s7-vendored/README.md).
- `v2`, the 2.0.0 candidate: `main` as version 2.0.0, plus [`backend-check.R`](backend-check.R)
  and `dbiDefineBackend()` from [`load-more/define-backend.R`](../2026-11-29-s7-s4-dispatch/load-more/define-backend.R) of #804.
  That is its merged version, which restores DBI's class definitions only where they differ from DBI's own.
  - A package conforms when its installed lazy-load database holds no copy of DBI's classes
    and no class definition (`.__C__`) that extends them.
    `R CMD INSTALL` freezes such entries from top-level `setClass()` and the like.
    So a fresh source install of such a package is refused too.
  - `dbConnect()` checks every namespace loaded since its last call, once `drv` is evaluated.
    `dbDriver()` does the same after finding the driver.
    A package that does not conform stops the call with one error of class `DBI_frozen_backend`.
    It names the package and its classes and points to a migration guide.
    The guide's address, `https://dbi.r-dbi.org/articles/backend-load-time.html`, is a placeholder: the guide does not exist yet.
  - `options(DBI.backend_check = "warn")` or the environment variable `R_DBI_BACKEND_CHECK=warn` turns the error into a warning.
    It warns once per package and session; `"none"` skips the check.
- 2.1.0 and 2.2.0 variants of `v2`, for E4:
  `v21add` gives `DBIObject` a slot `.dbi_ver` with prototype `1L`;
  `v21super` puts a new virtual class `DBIClosable` between `DBIObject` and `DBIConnection`.
  It comes with a generic `dbIsClosable()` and a method for it.
  From `v21add`, `v22default` changes the prototype of `.dbi_ver` to `2L`, `v22rename` renames it to `.dbi_rev`, and `v22remove` removes it.
- `v2s7` and its variants `v21s7add`, `v21s7super`, `v22s7default`, `v22s7rename` and `v22s7remove`: the same for DBI with S7 classes.
  They start from `s7m` of #804, whose `DBIConnection` already has the S7 property `.dbi`.
  They change S7 properties and parents instead of slots.

## Method

- E1, [`e1-rsqlite.sh`](e1-rsqlite.sh): RSQLite 3.54.1 as on CRAN (`top`) and converted with the codemod (`conv`).
  Each is installed against `main` and `v2` and loaded with each.
  [`probe-rsqlite.R`](probe-rsqlite.R) connects and queries, and [`frozen.R`](frozen.R) lists what each installation froze.
  RSQLite's test suite, which includes DBItest, runs with `NOT_CRAN=true`.
  It runs through [`run-tests.R`](../2026-11-29-s7/run-tests.R) of the first record.
  Load time of ten fresh processes uses [`load-time.R`](../2026-11-29-s7-s4-dispatch/load-time.R) of #804.
  [`bench-rsqlite.R`](bench-rsqlite.R) times dispatch in three interleaved rounds.
  `R CMD check --no-manual --ignore-vignettes` runs both sources against `main` and `v2`.
  `roxygen2::roxygenise(load_code = "installed")` runs on both sources, and the outputs are compared.
- E2, [`codemod.R`](codemod.R) and [`e2-survey.sh`](e2-survey.sh): the codemod on the 35 packages of [`e2-packages.txt`](e2-packages.txt).
  They are the packages whose classes extend DBI's classes in a parse-only survey of CRAN's reverse dependencies of DBI on 2026-11-29.
  Each package's CRAN source is installed as is against `main`, and converted against `v2`.
  [`e2-probe.R`](e2-probe.R) loads each installation under `v21add`, the converted one also under `v2`.
  It reports what the installation froze, whether the package's classes have DBI's new slot, and what the backend check says.
  Test suites that use testthat run as on CRAN, with `NOT_CRAN=false`, so that tests that need a server or credentials skip.
  The source as is runs with `main`, the converted source with `v2`.
  [`e2-deps.R`](e2-deps.R) installs the dependencies, hard and suggested, as binaries.
  [`e2-roxygen.sh`](e2-roxygen.sh) runs roxygen on each package that uses it, as is and converted, and compares the outputs.
  Each run loads its installed copy.
- E3, [`e3-break.sh`](e3-break.sh):
  [`e3-when.R`](e3-when.R) shows what a session has loaded when DBI's `.onLoad` runs for a backend's import.
  It also times finding DBI's reverse dependencies among the installed packages, and the check itself.
  [`e3-trap.R`](e3-trap.R) loads the package [`extsqlite/`](extsqlite/) under `v2` and `v21add`.
  `extsqlite` extends RSQLite's connection class at top level, as several packages on CRAN extend a backend's class.
  It loads with RSQLite converted, and with `probebackend` of the first record converted by the codemod, in both orders.
  [`e3-users.R`](e3-users.R) runs sf, pool and dbplyr with RSQLite under `main`, `v2` and `v21add`.
  [`e3-reload.R`](e3-reload.R) unloads and loads namespaces between two connections.
  [`e3-loadall.R`](e3-loadall.R) loads `probebackend` as is with `pkgload::load_all()`, as `devtools::test()` does.
  [`e3-callr.R`](e3-callr.R) connects from a callr worker whose library path has RSQLite as is first.
  The worker's parent has RSQLite converted.
- E4, [`e4-change.sh`](e4-change.sh): RSQLite converted and installed against `v2`, under each S4 variant and each S7 variant.
  The S7 backend `probes7` of [`2026-11-29-s7-vendored/`](../2026-11-29-s7-vendored/README.md) runs under each S7 variant.
  It runs as is and converted by the codemod, both installed against `v2s7`.
  [`e4-probe.R`](e4-probe.R) shows the slots or properties of new drivers and connections, their validity and a query.
  It also reads objects saved with `saveRDS()` under one version back under the next.
  [`e4-cache.R`](e4-cache.R) lists the definitions of DBI's classes in the class cache.
  RSQLite's test suite runs under four S4 variants and two S7 variants, and load time is measured as in E1.
- Toys, [`toys.sh`](toys.sh): the packages in [`toys/`](toys/), which a clean review of #807 found the codemod and the check mishandled.
  [`toys/cmlambda/`](toys/cmlambda/) has `.onLoad` written as `\(libname, pkgname)` without braces, and a generator `Foo <- setClass()`.
  It also has a method documented with `@describeIn`, and `setGeneric("summary")`.
  [`toys/cmoneline/`](toys/cmoneline/) has a one-line `.onLoad` followed by a function with braces.
  [`toys/s7toy/`](toys/s7toy/) uses an S7 class in `new_union()` and `new_property()` at top level.
  [`toys/s7noreg/`](toys/s7noreg/) extends DBI's S7 `DBIConnection` at top level without `S4_register()`, for the check.
  A second review added [`toys/s7colon/`](toys/s7colon/), which does the same with `S7::new_class()` and no S7 in its `NAMESPACE`.
  It added [`toys/s7alias/`](toys/s7alias/) too, which keeps `DBI::DBIConnection` under another name.
  It also added [`toys/cmassign/`](toys/cmassign/), whose `.onLoad` is made with `assign()`, and [`toys/cmtab/`](toys/cmtab/).
  `toys.sh` writes the latter's `.onLoad` with a tab between its arguments and its body in braces on the same line;
  air would replace the tab in a file of the repository.
  Each is converted, installed, run through roxygen as is and converted, and probed.
- E5, [`e5-cran.R`](e5-cran.R): `tools::CRAN_package_db()` for the current releases of the 35 packages.
  The CRAN archive gives the earlier ones.
  It prints the `URL` and `BugReports` fields of the seven packages "we" maintain, and no maintainer fields.
  It also prints the sentences of the [CRAN Repository Policy](https://cran.r-project.org/web/packages/policies.html)
  on changes that affect other packages.

[`run-all.sh`](run-all.sh) runs all of them and writes [`output/`](output/).

### The codemod

[`codemod.R`](codemod.R) reads a package's `R/` files in collation order with `parse()` and never evaluates them.
It moves top-level expressions into a function `.dbi_define_classes_and_methods(where)` in a new file `R/zzz-dbi-define.R`.
It moves those that call any of these outside a function literal:
`setClass()`, `setClassUnion()`, `setRefClass()`, `setValidity()`, `setOldClass()`, `setGeneric()`, `setMethod()`, `setReplaceMethod()`
and `setAs()`, and S7's `new_class()`, `S4_register()` and `method<-`.

- An assignment `X <- setClass(...)` becomes `assign("X", setClass(...), envir = where)`, and `X <- NULL` stays at top level.
- `S4_register()` gets `env = where`, as it defines its S4 class in its caller's environment.
- Top-level expressions that query classes or methods, such as `getMethod()` or `new()`, move too and are flagged.
- So do top-level expressions that refer to an object a moved assignment defines, such as `new_union()` or `new_property()` of an S7 class.
  At top level, they would see the placeholder `NULL`.
  Only references in the expression itself count: one hidden in a function that the expression calls is not seen.
  None of the 35 packages of E2 has such an expression; only the toy `s7toy` shows the move.
- A moved expression's roxygen block stays at top level, on `NULL`, with the tags roxygen would have derived from the call.
  These are `@name`, `@docType class`, `@exportClass`, `@exportMethod`, `@export <name>`, and `@usage` built from the method's formals.
  A generator `X <- setClass(...)` keeps `@export X` and `@aliases X`.
  A generic made from an existing function, such as `setGeneric("summary")`, gets the function's formals as usage.
  `@describeIn` becomes `@rdname`, which loses the item that `@describeIn` would add to the generic's page, and is flagged.
  `@rdname` takes the name of `@describeIn`'s target as the Rd file's name.
  That holds where the target is documented under its own name, as in the toy `cmlambda`;
  a target documented under another `@rdname` would get a page of its own (analysis).
  A block on any other moved call stays on the placeholder of its assignment, or on `NULL`, and is flagged.
- `.onLoad`, existing or added, first calls `.dbi_define()`.
  The codemod finds it in the parse data, assigned with `<-`, `=` or `<<-` to a function literal, also written `\()`.
  It wraps a body without braces in braces, and maps the parse data's columns to characters where a line has tabs.
  It re-parses the result and flags a failure.
  An `.onLoad` assigned anything else, or mentioned in any other way, is flagged for a hand edit, and no second `.onLoad` is added.
  Examples are `assign(".onLoad", ...)` and an `.onLoad` defined inside `if`.
  It calls `DBI::dbiDefineBackend()` where the installed DBI exports it, and the define function directly otherwise.
  So the converted package works with DBI 1.x as well.
  It does nothing once the namespace is sealed.
- It flags what it cannot handle or wants reviewed: a moved expression sharing a line with another, `setRefClass()`, and moved queries.
  Also platform-specific `R/` subdirectories, and definitions inside functions, which run at run time.
  Also methods whose definition it cannot find for `@usage`.

## Findings

### E1: RSQLite converted

- The codemod moves 51 expressions from 72 files, each with a roxygen block, and flags nothing.
  The counts are in [`output/e1-codemod.txt`](output/e1-codemod.txt).
  The diff touches 54 files, adds 415 lines and removes 132 ([`output/e1-rsqlite.diff`](output/e1-rsqlite.diff)).
  150 of the added lines are the new `R/zzz-dbi-define.R`.
  Most of the rest replace a `setMethod()` call by its roxygen tags on `NULL`.
- The installation as is freezes 3 class definitions and 38 method tables; the converted one freezes none.
  [`output/e1-probe.txt`](output/e1-probe.txt) has this and the probes that follow.
- The converted RSQLite, installed against `main` or `v2`, connects and queries when loaded with either.
  The source as is, installed against `main` or freshly from source against `v2`, is refused by `v2` in `dbConnect()`.
  With `R_DBI_BACKEND_CHECK=warn` or `none`, it works.
- RSQLite's test suite gives 881 tests, 0 failures, 63 skipped and 10707 passed expectations (`output/e1-tests-*.txt`).
  That holds for the source as is with `main`, and for the converted source in all four combinations of `main` and `v2`.
  The source as is, installed against `v2`, gives 186 errors in 218 tests with `v2`.
  With `R_DBI_BACKEND_CHECK=none`, it gives the same counts as with `main`.
- `R CMD check` gives status OK for the converted source against `main` and `v2`, and for the source as is against `main`.
  The source as is against `v2` gives 2 errors, in the examples and in the tests, both from the backend check (`output/e1-check-*.txt`).
- Loading takes longer, medians of ten fresh processes with DBI loaded already ([`output/e1-timing.txt`](output/e1-timing.txt)):
  192 ms for RSQLite as is with `main`, 219 ms converted with `main`, and 212 ms converted with `v2`.
  Converted and installed against `v2`, it took 225 ms to load with `main`.
  So defining the classes and the 51 methods at load time adds 20 to 33 ms here.
  The timings vary between runs: two earlier runs of this record, not kept, gave 15 to 36 ms and 41 to 47 ms.
- Dispatch does not change.
  Medians in three interleaved rounds of RSQLite as is with `main`, converted with `v2` and converted with `main`:
  - `dbIsValid()` took 7.0 to 12.1 µs;
  - `dbGetQuery()` on a ten-row table took 145 to 190 µs;
  - `dbConnect()` with `dbDisconnect()` took 0.95 to 1.04 ms.

  None of them was consistently faster or slower.
- Roxygen gives the same `NAMESPACE` and `man/` for the source as is and the converted source
  ([`output/e1-roxygen.txt`](output/e1-roxygen.txt)).
  A first version of the codemod wrote the usage of two methods without the defaults that their generics supply.
  The codemod now takes them from the generics, `isSQLKeyword()` and `make.db.names()` of DBI.

### E2: the codemod on CRAN's backends

From [`output/e2-codemod.txt`](output/e2-codemod.txt), [`output/e2-results.txt`](output/e2-results.txt)
and [`output/e2-roxygen.txt`](output/e2-roxygen.txt).

- The codemod moved 1381 top-level expressions in the 35 packages, between 1 (basedosdados) and 136 (odbc).
  All 35 converted sources parse and install against `v2`, as do the sources as is against `main`.
  ROracle's `configure` downloads Oracle's Instant Client itself, so it installed too.
  With a warm compiler cache, duckdb installed in under a minute; a first build with a cold cache took 18 minutes.
- All 35 converted installations freeze no class definition, and the check passes for them under `v2` and `v21add`.
  Under `v21add`, all 139 of their classes that extend `DBIObject` have DBI's new slot `.dbi_ver`, odbc's 24 among them.
- All 35 installations as is are refused under `v21add`, each naming itself.
  The exception is dittodb, whose import of RPostgres as is is named first.
  None of their classes has `.dbi_ver`, except 4 of dittodb's 11, which its `.onLoad` defines at run time.
- 29 packages have testthat suites.
  The other six, RGreenplum, RJDBC, ROracle, RPostgreSQL, sergeant and sparklyr, have none, so only loading was tried.
  All 29 give the same counts as is with `main` and converted with `v2`, 3130 tests in all.
  DatabaseConnector, RODBCDBI, RPresto, basedosdados and brickster have errors in both.
  They come from the test environment, such as missing drivers, credentials or network.
- A first run gave dittodb and FeatureExtraction one error each in the converted source only.
  Their tests call `.onLoad()` again in the loaded package, which cannot define classes into the sealed namespace.
  The generated `.dbi_define()` now does nothing once the namespace is sealed, and the counts are the same.
- Flags, for review by hand (`output/e2-codemod.txt`):
  - RAthena and noctua: a top-level `getMethod()`, as the survey found, moved with the definitions; their test results stay the same.
  - RPresto: two `setRefClass()` calls, moved, with their generators assigned at load time.
  - dittodb and odbc: `setClass()` inside functions, which runs at run time and needs nothing.
  - RAthena, noctua and odbc: a `dbQuoteIdentifier()` method whose definition is no function literal or top-level function.
    The codemod wrote no `@usage` for it.
  - sparklyr: a roxygen block on a call the codemod does not know, kept on a placeholder.
- No package needed a hand edit to install, load, pass the check and keep its test results.
- Roxygen, run on the source as is and on the converted source, each loading its installed copy:
  - 4 packages do not use roxygen: RJDBC, ROracle, RPostgreSQL and frostlake.
  - 6 fail with the source as is and converted alike: AzureKusto, DatabaseConnector, FeatureExtraction, brickster, ckanr and sparklyr.
    Their CRAN sources lack templates that roxygen needs, or roxygen cannot read R6 classes from the installed copy.
  - All 25 others write the same `NAMESPACE` from both sources.
  - 7 write the same `man/` too: RSQLite, RPostgres, adbi, basedosdados, bcdata, mdbr and sergeant.
  - The other 18 differ in some Rd files: odbc, RAthena and noctua in 9, the others in 1 to 7.
    In 11 of them, method aliases and usages differ by a trailing `ANY`, as in `dbExistsTable,duckdb_connection,ANY-method`.
    methods pads a method's signature with `ANY` to the length of the longest signature among the generic's methods.
    That depends on the methods registered, and the codemod, which only parses, writes the signature without padding.
    Most other differences are parameter entries that follow from a different or missing usage, and the order of entries.
  - `@inheritParams` fails on a converted block, which documents `NULL` with an explicit `@usage`.
    Roxygen gave 2 such warnings for bigrquery, 8 for RAthena, 2 for RGreenplum, 1 for RODBCDBI and 2 for RPresto.
    It gave 1 for connections, 7 for noctua and 5 for odbc, and none for the sources as is.
  - `tools::checkDocFiles()` finds Rd files with arguments in the usage but no documentation, which `R CMD check` reports as a warning.
    That happens for 7 converted packages: bigrquery (1 Rd file), RGreenplum (1), RPresto (3, against 1 as is), and RTrino (1).
    Also odbc (3), for example `DBI-tables.Rd` lacking `temporary`, `row.names`, `...`, `con`, `table` and `fields`.
    Also RAthena and noctua (6 each).
    In six of them this mostly follows from the failed `@inheritParams`.
    RTrino has no such failure; the review traced its undocumented arguments to a renamed Rd file.
    These need hand edits, such as `@param` copies, before a release; of our backends, bigrquery and odbc do.
    RSQLite, RPostgres, RMariaDB, adbi and duckdb need none.
  - A first run of roxygen showed more differences, which the codemod handles now.
    They came from blocks across blank lines, arguments given as `sig =` and `def =`, and class names with spaces.
    Also from named signatures, defaults that a generic supplies, replacement methods, and `%` in a default, which broke Rd files.

### The toys

From [`output/toys.txt`](output/toys.txt).

- `cmlambda` and `cmoneline`: the codemod wraps each `.onLoad` in braces with `.dbi_define()` first.
  In `cmoneline`, the one-line `.onLoad` is patched, not the function with braces that follows it.
  Both convert, install, run their `.onLoad`, pass the check, and their classes get `.dbi_ver` under `v21add`.
- Roxygen gives the same `NAMESPACE` and `man/` for `cmoneline`, and for `cmlambda` with one exception.
  The generic's page lacks the section "Methods (by class)" that `@describeIn` added, which the codemod flags.
  The generator's `export(Foo)` and alias and the usage of `setGeneric("summary")` come out as with the source as is.
- `s7toy`: `new_union()` and `new_property()` of the moved class move with it, flagged, and `make_bar()` works as before.
- `s7noreg`: the check refuses it under `v2s7` and `v21s7add`, where its class lacks `.dbi_ver`.
  A first version of the check, which looked at `.__C__` entries only, let it pass, as the review found.
- `s7colon` makes its class with `S7::new_class()` and has S7 only in its `DESCRIPTION`, not in its `NAMESPACE`.
  The check refuses it under `v2s7` and `v21s7add`; a second version, which scanned only packages importing S7, let it pass.
- `s7alias` is no backend but keeps `conn_class <- DBI::DBIConnection`.
  The check passes it; the second version refused it, and with it every connection, as its copy is never `identical()` to DBI's class.
  The check now skips S7 class objects that are themselves one of DBI's classes.
- `cmtab`: a tab before the `.onLoad`'s second argument, and its body on the same line in braces.
  A first version of the codemod wrote an unparseable file there; it now converts, installs and runs its `.onLoad`.
- `cmassign`: `assign(".onLoad", ...)` is flagged, and no second `.onLoad` replaces it.
  The converted package then defines no classes at load until `.dbi_define()` is called by hand.

### E3: the deliberate break

- When to check ([`output/e3-when.txt`](output/e3-when.txt)):
  - DBI's `.onLoad` runs while the backend that imports it is still loading.
    At that moment `loadedNamespaces()` lists RSQLite, but its code and classes are not there yet.
    So a check at DBI's load sees nothing to check.
  - R calls a hook on a package's load only for a package named in advance, with `setHook(packageEvent(<name>, "onLoad"))`.
    Finding the names with `installed.packages()` over 299 installed packages took 0.22 s in this run.
    Earlier runs, not kept, took 0.05 s to 2.1 s, depending on the file cache; 6 of the packages import DBI.
    The backends that convert call `dbiDefineBackend()` from their `.onLoad`, which is such a hook, but only for them.
  - So `v2` checks in `dbConnect()` and `dbDriver()`.
    A first version checked in `dbConnect()` before evaluating `drv`.
    `dbConnect(RSQLite::SQLite())` then loaded RSQLite only after the check and connected; that run is not kept.
    `v2` forces `drv` first.
    `library(RSQLite)` followed by `dbDriver("SQLite")` is refused too.
  - A check in `new()`, through an `initialize()` method for `DBIObject`, raised `new()` from 4.7 µs to 69 µs in #804.
    It was not tried again.
- The check's cost: its first call, with 43 namespaces loaded, took 34 ms, as it reads the index of every lazy-load database once.
  Afterwards, while no namespace is loaded or unloaded, it takes 4.3 µs, and 1.8 µs with `DBI.backend_check = "none"`.
  An empty function takes 0.2 µs.
  The timings vary: earlier runs of this record and a reviewer's rerun, not kept, had 12 to 22 ms and 3.3 to 5.4 µs.
- The check notices namespaces that change between connections ([`output/e3-sessions.txt`](output/e3-sessions.txt)).
  Unloading withr and loading RSQLite as is keeps 21 namespaces loaded; the next `dbConnect()` is refused, naming RSQLite.
  So is the next one after RSQLite converted was unloaded and RSQLite as is loaded under the same name.
  A first version of the check skipped its scan while the number of loaded namespaces stayed the same, and connected in the first case.
  The check now compares the namespaces' names, and a hook on each checked package's unloading makes it check that package again.
  A reload that bypasses `unloadNamespace()` runs no hook, and then goes unnoticed if the names stay the same.
  The review found one: `pkgload::unload("RSQLite")` while another package imports RSQLite, then loading RSQLite as is.
  Comparing the namespaces themselves instead took about 40 µs per call, in a measurement not kept here.
- A backend loaded with `pkgload::load_all()`, as `devtools::test()` does, passes the check and gets DBI's current slots.
  Its code was just sourced, so nothing in it is frozen.
- A callr worker whose library path has RSQLite as is first is refused, while its parent, with RSQLite converted, connects.
  The error reaches the parent as callr's error.
- A source install against the new DBI passed the version stamp of #804.
  This check refuses the CRAN source of RSQLite installed against `v2`, and `R CMD check` of that source fails (E1).
  CRAN's reverse-dependency checks install from source, so they would see every package that does not convert.
  That is analysis: only a local `R CMD check` of RSQLite with `NOT_CRAN=true` showed it.
- The load-order trap ([`output/e3-trap.txt`](output/e3-trap.txt)):
  - `extsqlite` freezes its class and copies of `DBIConnection` and `DBIObject`.
    Under `v21add`, loading it replaces DBI's own `DBIConnection` in the class cache with its copy without `.dbi_ver`.
  - `probebackend`, converted and loaded afterwards, still gets `.dbi_ver`.
    `dbiDefineBackend()` restores DBI's definition before it defines.
    Loaded before `extsqlite`, it gets it too.
    RSQLite, converted, loads before `extsqlite` as its import, and gets it as well.
    `extsqlite`'s own class keeps RSQLite's layout from its installation, without `.dbi_ver`.
  - With `extsqlite` loaded, every `dbConnect()` is refused with the error naming `extsqlite`, also for RSQLite and `probebackend`.
    With `R_DBI_BACKEND_CHECK=warn`, the first `dbConnect()` warns once, naming `extsqlite`, and all three connect.
- Packages that are no backends ([`output/e3-users.txt`](output/e3-users.txt)):
  sf 1.1.3, pool 1.0.5 and dbplyr 2.6.0 freeze no class that extends DBI's.
  sf and pool freeze method tables with DBI's classes in the signature, which refer to classes by name.
  With RSQLite converted, sf's `st_write()` through a connection works under `main`, `v2` and `v21add`.
  So do a query through a pool and dbplyr's `collect()`, and the check passes.
  The survey found methods for DBI's classes, and no class extending them, also in biglm, biglmm, dbMatrix, dbProject and SCDB.
  They were not run here.
  Packages that extend a backend's class need converting: Andromeda, FeatureExtraction, basedosdados, rangeMapper and RGreenplum (E2).

### E4: changing DBI's classes after 2.0.0

From [`output/e4-s4.txt`](output/e4-s4.txt) and [`output/e4-s7.txt`](output/e4-s7.txt) unless stated.

- RSQLite converted, installed once against `v2`, follows each S4 variant without reinstalling.
  New drivers and connections have `.dbi_ver` 1 under `v21add`, 2 under `v22default`, and `.dbi_rev` under `v22rename`.
  They have no such slot under `v22remove`, and they are valid and query under all.
  Under `v21super`, `is(con, "DBIClosable")` and `dbIsClosable(con)` are `TRUE`.
- RSQLite's test suite gives the same counts as in E1 under all five S4 variants after 2.0.0 (`output/e4-tests-*.txt`).
  It does so under `v2s7`, `v21s7add` and `v21s7super` too, which make DBI's classes S7 classes.
  So DBI could move its classes to S7 in a 2.x release without reinstalling converted S4 backends.
  Under the S7 variants, RSQLite's connections get the S7 property `.dbi` and the S4 slots `_S7_class` and `_S7_version`.
  Under `v21s7add`, they also get `.dbi_ver`.
- RSQLite as is, installed against `main`, does not follow, with `R_DBI_BACKEND_CHECK=none`.
  Under `v21add` its objects have no `.dbi_ver`.
  Under `v21super`, `is(con, "DBIClosable")` is `FALSE` and `dbIsClosable()` finds no method.
- Objects saved with `saveRDS()` keep the layout of their version.
  A driver and a connection saved under `main` with RSQLite as is stay valid under `v2` with RSQLite converted, and the driver connects.
  Under `v21add` they are invalid, as below.
  Read under a version that adds or renames a slot, a driver or connection fails `validObject()`.
  The message is "slots in class definition but not in object", and the new slot cannot be read.
  `dbConnect()` with such a driver still works.
  Read under a version that changes only a default or removes the slot, they stay valid.
  A connection read back is not valid as a connection, as its pointer is gone, whatever the version.
- `probes7`, converted and installed against `v2s7`, follows `v21s7add`, `v22s7default`, `v22s7rename` and `v22s7remove`.
  `probes7` as is is refused by the check under `v2s7` and `v21s7add`.
  With `R_DBI_BACKEND_CHECK=none` it works but lacks `.dbi_ver`.
- Under `v21s7super`, `dbGetQuery()` on the converted `probes7` fails in S4 method selection.
  The error is "'length = 2' in coercion to 'logical(1)'".
  The class cache then holds two definitions of `DBIConnection`, from DBI and from `probes7`.
  `S4_register()` in `probes7` copies the new parent chain into the backend's namespace, with the backend as package.
  Under `v21s7add` there is one definition.
  RSQLite, an S4 backend, is not affected.
- Objects of `probes7` saved under `v21s7add` and read under the 2.2.0 variants keep `.dbi_ver` 1.
  They stay valid even where it was renamed or removed, and their driver still connects.
  An S7 object carries its class, as saved, in its `S7_class` attribute.
- Load time ([`output/e4-load-time.txt`](output/e4-load-time.txt)), medians of ten fresh processes:
  RSQLite converted took 189 ms with `v2`, 217 ms with `v21add` and 231 ms with `v21s7add`;
  `probes7` took 40 ms as is, and 102 ms and 100 ms converted with `v2s7` and `v21s7add`.
  Earlier runs of this record, not kept, gave 42 to 46 ms and 107 to 120 ms for `probes7`.

### E5: how fast the affected packages release

From [`output/e5-cran.txt`](output/e5-cran.txt), as of 2026-11-30.

- The `URL` and `BugReports` fields of RSQLite, RPostgres, RMariaDB, odbc, bigrquery and adbi point to the r-dbi organization on GitHub.
  Those of duckdb point to duckdb/duckdb-r.
- 34 of the 35 packages are on CRAN now; RPresto is not.
- Release gaps in the five years before 2026-11-30, median per package and then the median over packages:
  146 days for all 34, 178 days for our seven, 144 days for the other 27.
  These medians leave out the 9 packages with fewer than two releases in those five years, so they cover 25 packages, 7 and 18.
  The 9 left out are the slowest: RGreenplum, RODBCDBI and sergeant did not release, and RJDBC, ROracle, RTrino, ckanr, frostlake
  and rangeMapper released once, RTrino and frostlake for the first time.
  RSQLite (34 days) and duckdb (24 days) release often; RPostgres, RMariaDB, bigrquery and adbi about every 180 to 240 days.
- Six packages last released more than three years ago.
  They are RODBCDBI (2016), RGreenplum (2018), sergeant (2021), RJDBC and rangeMapper (2022), and ckanr (2023).
- The share of the 34 packages with at least one release within a window, averaged over windows ending every 30 days in the last four years:
  12 % for 4 weeks, 21 % for 8 weeks, 29 % for 13 weeks, 44 % for 26 weeks and 60 % for 52 weeks.
  So a notice of a quarter would see about a third of the packages release without being asked.
- The CRAN Repository Policy, revision 6985, says:

  > If an update will change the package's API and hence affect packages depending on it, it is expected that you will contact
  > the maintainers of affected packages and suggest changes, and give them time (at least 2 weeks, ideally more)
  > to prepare updates before submitting your updated package.

  It also says:

  > Changes to CRAN packages causing significant disruption to other packages
  > must be agreed with the CRAN maintainers well in advance of any publicity.

## Conclusion

Backends can define their classes and methods when they load, with a mechanical change.
The codemod converted RSQLite and the other 34 CRAN packages whose classes extend DBI's without a hand edit to their code.
They install, load, freeze nothing of DBI's classes, and keep their test results, DBItest included for RSQLite.
Roxygen writes the same `NAMESPACE` for all of them that use it, but 18 of 25 need a review of their Rd files.
Seven, bigrquery and odbc among our backends, need hand edits to their documentation before `R CMD check` passes without a warning.
Their classes then follow DBI's current classes, and a converted package also works with DBI 1.x.
The cost is 15 to 47 ms more to load RSQLite across runs, and roxygen tags that the codemod writes out where it can.

A DBI 2.0.0 that refuses packages whose installation froze such classes catches fresh source installs too.
So `R CMD check` of an unconverted backend fails, and CRAN's reverse-dependency checks would see every package that did not convert;
the latter is analysis.
The check runs in `dbConnect()` and `dbDriver()` for 3 to 6 µs once a first scan is done, and has an escape hatch.
Together with `dbiDefineBackend()`, it avoids the load-order trap of #804.
It also refuses every connection while any stale package is loaded, which is the price of catching packages that extend a backend's class.

After 2.0.0, DBI can add, change, rename and remove slots, add a superclass, and move its classes to S7:
RSQLite, converted and installed once, follows each change and passes its test suite.
Saved objects keep their old layout, and an S7 backend breaks on a new S7 superclass until S7's registration with S4 is fixed.

CRAN's policy asks for at least two weeks' notice, and for agreement on significant disruption.
The 25 affected packages with two releases or more in five years release with a median gap of 146 days.
That argues for a notice of several months, and for pull requests over notices.

## Release process (sketch)

Week 0 is the start of phase 1.
Each phase names its entry and exit criteria and the evidence behind them.
The weeks are a proposal, sized by E5; they are not measured.

- **Phase 0, before week 0: tooling.**
  - Entry: this record.
  - Work: publish the codemod with a migration guide, for example as a function in DBItest or as a script in DBI's repository.
    Release DBI 1.4.0 with `dbiDefineBackend()` and the check, off by default.
    Maintainers and reverse-dependency checks can then turn it on.
    Add a DBItest test that fails when the backend under test froze a class that extends DBI's.
  - Exit: DBI 1.4.0 on CRAN.
  - Evidence: converted packages call `dbiDefineBackend()` only where DBI exports it, and work with DBI 1.x without it (E1, E2).
    So no backend has to wait for 1.4.0, but only `dbiDefineBackend()` protects against the load-order trap (E3).
- **Phase 1, weeks 0 to 12: our backends.**
  These are RSQLite, RPostgres, RMariaDB, odbc, bigrquery and adbi, whose `URL` and `BugReports` point to the r-dbi organization.
  duckdb is the seventh (E5).
  - Entry: the codemod and the guide exist.
  - Work: run the codemod, review its flags and the roxygen output, and release each package.
    bigrquery and odbc need `@param` entries by hand where `@inheritParams` no longer reaches (E2).
  - Exit: all seven on CRAN, each freezing no class that extends DBI's, as `frozen.R` checks, and with unchanged test results.
  - Evidence: RSQLite converted passes its tests, DBItest included, and `R CMD check` against DBI 1.x and the candidate (E1).
    E2 has the outcome for each of the seven.
    RPostgres, RMariaDB, bigrquery and adbi release about every 180 to 240 days (E5), so each needs a release for this alone.
- **Phase 2, weeks 4 to 28: the other packages.**
  These are the other backends of E2, and the packages that extend a backend's class.
  The latter are Andromeda, FeatureExtraction, basedosdados, rangeMapper and RGreenplum.
  - Entry for the other backends, from week 4: the codemod and the guide published; they need none of our backends.
  - Entry for the packages that extend a backend's class: the backend they extend released converted, by week 12 at the latest.
    Their checks under the candidate pass only then.
  - Work: one issue or pull request per package with the codemod's output, and a list of their state.
    From week 8, a reverse-dependency check against the candidate with the check on, repeated every four weeks.
  - Exit: at least 16 weeks since each package's notice, so week 28 for those notified at week 12.
    That is well over CRAN's "at least 2 weeks, ideally more" (E5).
  - Evidence: the codemod's success rate and the hand edits per package (E2).
    Of all 34 packages on CRAN, about 29 % release within any 13 weeks and 44 % within 26 weeks without being asked (E5).
    Six have not released for three years or more and will likely not convert.
- **Phase 3, about week 28: DBI 2.0.0.**
  - Entry: phase 1 done, and phase 2's notice period over.
    Also the break agreed with the CRAN maintainers in advance, as the policy asks for "significant disruption" (E5).
  - Work: submit DBI 2.0.0 with the check as an error.
  - Exit: DBI 2.0.0 on CRAN; CRAN asks the maintainers of failing packages to fix them, or archives them.
  - Evidence: the check refuses a fresh source install of an unconverted backend (E1, E3).
    Its `R CMD check` fails in the examples and tests.
    CRAN's reverse-dependency checks install from source, so they would see every package that did not convert (analysis).
    Converted packages pass (E1, E2).
    The escape hatch lets users keep working with a stale package, at their own risk (E1, E3).
- **Phase 4, after 2.0.0: DBI changes its classes.**
  - Entry: DBI 2.0.0 on CRAN.
  - Work: from 2.1.0 on, add slots or properties, change defaults, add superclasses, or move the classes to S7.
    Backends need not reinstall.
  - Evidence: RSQLite converted, installed against 2.0.0, follows all S4 changes and the move to S7 (E4).
    Saved objects of a changed layout need a migration path (E4).
    An S7 backend breaks on a new S7 superclass until S7's registration with S4 is fixed (E4).

## Remaining limitations

Most severe first.
Each says whether an experiment showed it or it is analysis.

- **A stale package anywhere in the session stops every connection.**
  The check refuses all `dbConnect()` calls while any loaded package froze DBI's classes (E3, shown).
  That includes connections to converted backends that the stale package has nothing to do with.
  This makes the break visible and gives CRAN's checks something to fail on.
  But a user with one unmaintained package loses DBI altogether until they set the escape hatch.
  Relevance: high, for users of the six packages that have not released for three years (E5).
  Refusing only the stale package's own classes would be milder.
  But its copies of DBI's classes would still poison the class cache (E3).
- **An S7 backend breaks when DBI adds an S7 superclass.**
  `S4_register()` in the backend copies DBI's parent chain into the backend's namespace (E4, shown with the probe backend).
  With a new parent, the class cache ends up with two definitions of `DBIConnection`, and S4 dispatch fails.
  Relevance: high once DBI moves to S7, low before: no S7 backend is on CRAN, and S4 backends are not affected.
  It needs a change to S7's registration with S4, or no new S7 superclasses in DBI.
- **Saved objects keep their layout.**
  S4 objects saved under one version fail `validObject()` and lack the new slot after a slot is added or renamed (E4, shown).
  Drivers read back still connect, and connections cannot be reused after `readRDS()` anyway.
  S7 objects carry their class and stay valid, but keep the old properties (E4, shown).
  Relevance: medium.
  DBI would need `updateObject()` methods, or code that reads such slots with a default when they are missing.
- **Packages that extend a backend's class must convert too.**
  Until they do, a converted backend gains nothing for their objects.
  Their classes keep the layout of their installation (E3, E2, shown).
  Relevance: medium; five such packages are on CRAN (E2).
- **The check sees only packages that are loaded when `dbConnect()` or `dbDriver()` runs.**
  Objects read with `readRDS()` or made with `new()` before any connection are not checked (analysis).
  Neither are packages loaded after the last connection, until the next call.
  A package unloaded without `unloadNamespace()` and loaded again under the same name goes unnoticed, as with `pkgload::unload()`
  of a package that another one imports (found in review, not recorded here).
  Relevance: low; a connection is what a backend is used for.
- **Packages outside CRAN, and packages that only suggest a backend.**
  Backends on Bioconductor or only on GitHub are not in the survey, and no reverse-dependency check of CRAN's reaches them (analysis).
  They learn of the break from their users, unless the outreach of phase 2 finds them.
  A package that only suggests a backend and connects in its tests or examples fails its CRAN checks under DBI 2.0.0
  until that backend converts (analysis).
  Converting our backends first, in phase 1, limits this to the other backends.
- **Worker processes and project libraries can hold stale copies.**
  A callr worker whose library path has an unconverted RSQLite first is refused, while its parent, with RSQLite converted, connects
  ([`output/e3-sessions.txt`](output/e3-sessions.txt), shown).
  The same holds by analysis for parallel workers and for renv libraries that pin an unconverted backend; neither was run.
- **Objects saved under DBI 1.x with an unconverted backend.**
  A driver and a connection saved under `main` with RSQLite as is stay valid when read under the 2.0.0 candidate with RSQLite converted.
  The driver connects (E4, shown).
  Read under a 2.1.0 that adds a slot, they are invalid, as for any object saved before such a change.
- **The codemod needs review, and roxygen sometimes a hand edit.**
  The codemod writes `@usage` from the method's own formals.
  Two of RSQLite's methods lose the defaults that their generics add (E1, shown).
  It writes no `@usage` where the method is no function literal or top-level function (E2, shown).
  `@describeIn` turns into `@rdname`, and the generic's page loses the method's item (toys, shown).
  Blocks on calls it does not know stay on a placeholder, and an `.onLoad` that is no function literal needs a hand edit (flagged).
  Roxygen writes a different `man/` for 18 of the 25 packages where it runs, mostly by a trailing `ANY` in method signatures (E2, shown).
  `@inheritParams` fails on converted blocks, which leaves undocumented arguments in 7 packages, a warning in `R CMD check` (E2, shown).
  Copying the inherited `@param` entries, or keeping a function object that roxygen can inherit from, was not tried.
- **Loading takes longer.**
  RSQLite converted loads in 15 to 47 ms more than as installed, and the S7 probe in 60 to 75 ms more (E1, E4, shown).
  Dispatch is unchanged, and the check costs a few microseconds per connection after a first scan of 12 to 34 ms (E1, E3, shown).
- **Frozen method tables stay.**
  Converted packages register their methods at load time.
  Packages that only add methods for DBI's classes, such as sf and pool, keep frozen method tables (E3, shown).
  They refer to DBI's classes by name, so changes to slots and superclasses do not matter (E4).
  Renaming a class or moving a generic to S7 would (analysis).
- **Tests that need a database server did not run** (E2), and CRAN's binaries for Windows and macOS were not tried.

## Not tested

- A backend that has S7 only in `Suggests`.
  The check scans S7 classes only of packages with S7 in their `NAMESPACE`, `Depends` or `Imports`, so it would not scan such a backend.
- The codemod's flag for an `.onLoad` "mentioned in another form" also counts calls of `.onLoad`.
  So `.onAttach <- function(l, p) .onLoad(l, p)` next to a correctly patched `.onLoad` gets a needless flag to call `.dbi_define()` by hand;
  the conversion itself is right (found in review, not recorded here).
- Backends against a real database server; tests that need one skip in E2.
- The test suites that do not use testthat, and duckdb's test suite outside CRAN mode.
- `R CMD check` of the packages of E2, other than RSQLite.
- Roxygen on the 6 packages of E2 where it fails with the source as is, and `R CMD check` of the Rd files that roxygen writes.
- A codemod mode that keeps the source as is and defers the definitions to `.onLoad`.
  Local versions of `setClass()` and the like could queue their calls.
  It would leave roxygen untouched, but masks functions of the methods package.
- A check of DBItest that a backend freezes nothing, so that backends see the requirement in their own tests before DBI 2.0.0.
  Under `pkgload::load_all()`, as `devtools::test()` runs, the check of DBI passes a backend that defines its classes at top level (E3).
  The code was just sourced, so nothing is frozen, and the classes follow DBI's current ones.
  Only an installed copy shows the break, as in `R CMD check`; a DBItest check would have to parse the sources instead.
- Backends on Bioconductor or only on GitHub, and packages that only suggest a backend.
- parallel's workers and renv libraries.
- Windows and macOS binaries built by CRAN, and other platforms and older R versions.
- An S7 backend that registers its classes with S4 without copying DBI's classes into its namespace.
  The S7 superclass case would need it.
- Classes that extend DBI's classes and are created at run time, as odbc does for each DBMS.
  #804 showed they complete against DBI's current classes.

## Replicating

```sh
experiments/2026-11-30-dbi2-release/run-all.sh <DBI checkout>
```

`run-all.sh` keeps libraries, sources and logs in `$WORK`, by default `${TMPDIR:-/tmp}/dbi2-release`.
It installs missing dependencies from the default repositories into `$WORK/lib/deps` and `$WORK/lib/e2deps`.
It downloads the source tarballs of S7 1.0.0, RSQLite 3.54.1 and the packages of [`e2-packages.txt`](e2-packages.txt).
They come from CRAN or its archive.
E2 needs the Ubuntu packages listed above; packages whose system libraries are missing fail to install and are recorded so.
It takes about two hours, most of it compiling duckdb and running test suites.
If E2 is cut short, `E2_RESUME=true experiments/2026-11-30-dbi2-release/e2-survey.sh` continues it.
`e2-roxygen.sh` skips the packages it has done already.
The recorded output replaces the work directory by `$WORK`, the default R library by `<R library>`, and the home directory by `~`.
It also drops the lines that start with `ℹ` or `This persists`, and those with `duckdb is storing`.
