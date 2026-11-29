# The `.dbi` slot and backends installed against another DBI

*What it measures:*
what works and what fails with the `.dbi` slot that [#794](https://github.com/r-dbi/DBI/pull/794) adds
to `DBIConnection`, `DBIResult` and `DBIResultArrow`,
for backends installed against a DBI without the slot and then used with a DBI with it, without reinstalling.
Also for objects saved with `saveRDS()` before, after reinstalling the backends, and in the reverse direction.

*When and on what:*
2026-11-29, R 4.5.3 on Linux x86_64, methods 4.5.3.
The old DBI is `main` at `225cff5`, the refreshed DBI is the head of #794 at `e8769ad`;
both have the version 1.3.0.9018, so the scripts record the commit as `RemoteSha` in the installed `DESCRIPTION`.
RSQLite 3.54.1, compiled from the CRAN source tarball against each DBI, not the preinstalled binary.
Two minimal backends written for the experiment, [`minibackend/`](minibackend/) and [`minicopy/`](minicopy/).
[`output/versions-1-old-dbi.txt`](output/versions-1-old-dbi.txt) and its siblings have the versions as each step saw them.

*What it supports:*
the comment in `R/dbi-state.R` of #794 that DBI accesses the slot with `attr()` and never with `@`,
and the advice in its documentation to read the slot with `attr(x, ".dbi", exact = TRUE)`.
DBI has no handbook, so no leaf cites this record yet.

## Method

[`run-all.sh`](run-all.sh) installs DBI and the backends into a private library that comes first in `R_LIBS`,
with the default libraries behind it for the dependencies.
It builds each DBI with `R CMD build` from a `git archive` of the commit without `experiments/`, then installs the tarball.
Each R step runs in a fresh `Rscript` process.

1. The old DBI.
2. `minibackend`, `minicopy` and RSQLite installed against it.
   [`save-objects.R`](save-objects.R) saves a result and a connection of `minibackend` and of RSQLite with `saveRDS()`.
   [`probe.R`](probe.R) runs as a baseline.
3. The refreshed DBI installed over it, without reinstalling the backends.
4. `probe.R` again.
5. `minibackend` and RSQLite reinstalled against the refreshed DBI, `minicopy` not, then `probe.R`.
6. `minicopy` reinstalled against the refreshed DBI, then the old DBI installed over it, then `probe.R`.

`minibackend` has a driver, a connection class `contains = "DBIConnection"` with two slots of its own,
a result class `contains = "DBIResult"`, an `initialize()` method for the connection that calls `validObject()`,
and methods for `dbConnect()`, `dbSendQuery()`, `dbFetch()`, `dbHasCompleted()`, `dbClearResult()` and `dbDisconnect()`.
Its `NAMESPACE` has `import(DBI)`, as RSQLite's has.
`minicopy` has one connection class, and its `NAMESPACE` has only `importFrom(DBI, dbConnect)`,
so DBI's class metadata is not imported.

For each backend, `probe.R` prints the class definitions as the session sees them, a connection from `dbConnect()`,
one from `new()`, a result from `dbSendQuery()`, and the objects saved in step 2.
Then it loads `minicopy`, prints the definition of `DBIConnection` before and after,
and defines a subclass of `DBIConnection` in the global environment after loading it.
The output has each expression followed by its value or by the message of the error it signals.
The scripts replace the private library by `<lib>`, the scratch directory by `<work>`, the DBI checkout by `<DBI checkout>`,
the user library (`R_LIBS_USER`) by `<user library>`, R's home by `<R home>`, and environment addresses by `<environment>`.
They also strip trailing spaces, so that the padding R prints after paths does not depend on their length.

## Findings

### Backends installed against the old DBI, used with the refreshed DBI

From [`output/probe-2-new-dbi-old-backends.txt`](output/probe-2-new-dbi-old-backends.txt).

- Both backends load without a warning, and `dbConnect()`, `dbSendQuery()`, `dbFetch()`, `dbClearResult()` and `dbDisconnect()` work.
- The session's `DBIConnection` has the slot: `slotNames("DBIConnection")` is `".dbi"`, and `isVirtualClass("DBIConnection")` is `TRUE`.
  The backends' classes do not: `slotNames("MiniConnection")` is `"name" "state"`,
  and `slotNames("SQLiteConnection")` lists RSQLite's nine slots without `.dbi`.
  `getClass("MiniConnection")` is identical to the object `.__C__MiniConnection` in minibackend's namespace,
  which comes from the package's lazy-load database written at installation.
  `is(con, "DBIConnection")` is `TRUE`.
- `dbConnect()` returns an object with the attribute `.dbi`, set by DBI's generic with `attr<-`, holding the driver as `drv`.
  `attr(con, ".dbi", exact = TRUE)` returns it, and so do `con@.dbi` and `slot(con, ".dbi")`:
  `@` reads an attribute of that name whatever the class definition says.
  Likewise for results: `attr(res, ".dbi", exact = TRUE)$conn` is identical to the connection, and `res@.dbi` works.
  `validObject(con)` and `validObject(con, complete = TRUE)` return `TRUE`.
- `str(con)` shows "with 2 slots" for `minibackend` and "with 9 slots" for RSQLite, without `.dbi`.
- Objects that did not pass through DBI's generics have no attribute, and `@` fails.
  For a connection from `new()`, `direct@.dbi` and `slot(direct, ".dbi")` fail with
  `no slot of name ".dbi" for this object of class "MiniConnection"`, and the same for `"SQLiteConnection"`.
  `attr(direct, ".dbi", exact = TRUE)` returns `NULL`.
- Assigning with `@` fails: `after@.dbi <- list()` signals `‘.dbi’ is not a slot in class “MiniConnection”`,
  and the same for `“SQLiteConnection”`.
  `attr(after, ".dbi") <- list()` works, the object is then not `identical()` to the one before,
  and `after@.dbi` returns `list()`.
- Objects saved with `saveRDS()` under the old DBI have no attribute after `readRDS()`.
  `old_con@.dbi` fails with `no slot of name ".dbi" for this object of class "MiniConnection"`,
  `old_res@.dbi` with `no slot of name ".dbi" for this object of class "MiniResult"`, and the same for RSQLite's classes.
  `validObject(old_con, complete = TRUE)` returns `TRUE`.
  `dbSendQuery(old_con, "SELECT 1")` of `minibackend` works and returns a result with `conn` in `.dbi`, readable with `@` too.
  For RSQLite, the saved objects fail regardless of DBI: `dbSendQuery(old_con, ...)` signals `bad_weak_ptr`
  and `dbFetch(old_res)` signals `Invalid result set`, as an external pointer does not survive `saveRDS()`.
  The baseline with the old DBI shows the same two errors
  ([`output/probe-1-old-dbi-old-backends.txt`](output/probe-1-old-dbi-old-backends.txt)).

### Backends reinstalled against the refreshed DBI

From [`output/probe-3-new-dbi-new-backends.txt`](output/probe-3-new-dbi-new-backends.txt).

- `slotNames("MiniConnection")` is `"name" "state" ".dbi"`, and RSQLite's classes have `.dbi` as their tenth slot.
  `str(con)` shows the slot.
- A connection from `new()` has the attribute from the prototype: `direct@.dbi` and `slot(direct, ".dbi")` return `list()`,
  and `direct@.dbi <- list()` works and leaves the object `identical()` to the one before.
- The objects saved under the old DBI still have no attribute, and `old_con@.dbi` fails with the same message as before.
  Now `validObject()` fails for them too:
  `invalid class “MiniConnection” object: slots in class definition but not in object: ".dbi"`,
  and the same for `“SQLiteConnection”`.
  `attr(old_con, ".dbi", exact = TRUE)` returns `NULL` without an error, and `dbSendQuery(old_con, ...)` of `minibackend` still works.

### The reverse: backends installed against the refreshed DBI, used with the old DBI

From [`output/probe-4-old-dbi-new-backends.txt`](output/probe-4-old-dbi-new-backends.txt).

- Both backends load without a warning, and all calls work.
  `slotNames("DBIConnection")` is empty, while the backends' classes keep `.dbi` from their installation.
- `identical(con@.dbi, list())` and `identical(res@.dbi, list())` are `TRUE`:
  the value is the prototype's, because the old DBI's generics store nothing.
  With the refreshed DBI, both are `FALSE`, as the generics store the driver and the connection.
  `validObject(con, complete = TRUE)` returns `TRUE`.
- The objects saved under the old DBI fail `validObject()` with the message of the previous section.

### A backend that does not import DBI's class metadata

`minicopy` has `importFrom(DBI, dbConnect)` and neither `importClassesFrom(DBI, ...)` nor `import(DBI)`.
Its namespace then holds copies of `DBIConnection` and `DBIObject`, as `.__C__DBIConnection` and `.__C__DBIObject`,
as they were when it was installed; `minibackend` and RSQLite, with `import(DBI)`, hold only their own classes.

- With the refreshed DBI and `minicopy` installed against the old one,
  loading `minicopy` replaces the session's definition of `DBIConnection`
  ([`output/probe-3-new-dbi-new-backends.txt`](output/probe-3-new-dbi-new-backends.txt), last section).
  The last section of [`output/probe-2-new-dbi-old-backends.txt`](output/probe-2-new-dbi-old-backends.txt) shows the same replacement
  and the same result for `LaterConnection`.
  `getClass("DBIConnection")` and `slotNames("DBIConnection")` lose `.dbi`, while the definition in DBI's namespace keeps it.
  The reinstalled `MiniConnection` keeps its own `.dbi` slot, and `new("MiniConnection", ...)` still gets the attribute.
  A class defined in the global environment after loading `minicopy` inherits the copy:
  `slotNames("LaterConnection")` is `"name"`, and `new("LaterConnection", ...)` has no `.dbi` attribute.
- In the reverse direction, `minicopy` installed against the refreshed DBI
  makes `slotNames("DBIConnection")` `".dbi"` in a session with the old DBI,
  and a subclass defined afterwards gets the slot and the attribute
  ([`output/probe-4-old-dbi-new-backends.txt`](output/probe-4-old-dbi-new-backends.txt), last section).

## Mechanism

S4 stores the complete definition of a class, with the slots it inherits from DBI's classes,
in the namespace of the package that defines it, in the lazy-load database written when that package is installed.
Loading the package does not recompute the definition from the current `DBIConnection`,
so a backend keeps its install-time view of the slots until it is reinstalled.
That view decides `slotNames()`, `str()`, `validObject()`, the prototype that `new()` starts from, and what `@<-` accepts.
`@` and `slot()` read the attribute of that name directly and fail only if it is absent,
and `attr()` reads and writes it whatever the definition says.
A package that does not import DBI's class metadata also keeps copies of DBI's classes.
When `setClass()` records the new subclass in its superclasses, `setIs()` calls `.findOrCopyClass()` with the purpose `"subclass"`.
That looks for `.__C__DBIConnection` with `findClass()`, from the package's namespace through its imports.
If the metadata is not visible there, methods writes the superclass's definition, with the subclass recorded,
into the package's namespace without a warning, and likewise for `DBIObject`.
On load, `cacheMetaData()` passes every `.__C__*` object of the namespace to `.cacheClass()`.
The copy has `@package == "DBI"`, so it overwrites the entry for `DBIConnection` in the session's class table.
That is what `getClass()`, `slotNames()` and a class defined in the global environment after loading it see.
The subclasses tested keep their own stored definitions.

## Conclusion

With backends installed against a DBI without the slot, the generics of #794 work, and their state is readable with `attr()`.
`@` happens to read it for objects that came through DBI's generics, but fails with `no slot of name ".dbi"`
for any object that did not, such as one from `new()` or one saved before, and `@<-` fails outright.
Reinstalling the backend makes `@` work for new objects, but not for objects saved before,
which then also fail `validObject()` because their class now has a slot they lack.
`attr(x, ".dbi", exact = TRUE)` signals no error in any case tested, which supports reading the slot with `attr()` only.
It returns `NULL` for objects saved before, for objects from `new()` with a backend installed against the old DBI,
and for objects from `new()` of classes that inherit a stale copy of `DBIConnection`, such as `CopyConnection` and `LaterConnection`,
so callers must handle `NULL` as well as a list.

## Not tested

- `DBIResultArrow` and the generics `dbSendStatement()` and `dbSendQueryArrow()`.
- Backends other than RSQLite and the minimal ones, and RSQLite as a binary from a repository.
- Objects saved under the refreshed DBI and read back with the old DBI or with backends installed against the old DBI.
- Backends that create connections or results without DBI's generics, for example by calling their own methods or `new()` internally.
- Older R versions, and platforms other than Linux.

## Replicating

```sh
git fetch origin +refs/heads/main:refs/remotes/origin/main
experiments/2026-11-29-dbi-slot-old-backend/run-all.sh
```

The script takes the DBI checkout as its argument, by default the one that holds it,
and needs the two commits there, `OLD_REF` and `NEW_REF` to name others.
It keeps the library, sources and logs in `$WORK`, by default `${TMPDIR:-/tmp}/dbi-oldbackend/work`, which it empties first.
It downloads the source tarball of RSQLite from CRAN and compiles it twice, which needs RSQLite's dependencies installed.
It took about four minutes, and it rewrites [`output/`](output/).
