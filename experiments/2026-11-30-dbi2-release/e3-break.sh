#!/bin/bash
# E3: the deliberate break of the 2.0.0 candidate v2.
# When to check, what the check costs, dbDriver(), the load-order trap with a stale package that extends a backend's class,
# and packages that are no backends: sf, pool and dbplyr.
# R CMD check of RSQLite's unconverted source against v2 is in e1-rsqlite.sh, packages of CRAN in e2-survey.sh.
# Writes $WORK/out/e3-*.txt. Requires e1-rsqlite.sh to have run, and sf, pool and dbplyr in E2DEPS (e2-deps.R).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib.sh"
E2DEPS=${E2DEPS:-$L/e2deps}
T=$WORK/e3
rm -rf "$T"
mkdir -p "$T"
inst ext-conv "$here/extsqlite" "$L/rsq-conv-main" "$L/main"
inst ext-top "$here/extsqlite" "$L/rsq-top-main" "$L/main"
Rscript "$here/codemod.R" "$here/../2026-11-29-s7/probebackend" "$T/probebackend" > "$O/e3-codemod-probebackend.txt"
(cd "$T" && diff -ruN "$here/../2026-11-29-s7/probebackend" probebackend | grep -v '^diff -ru' |
  sed -E -e 's/^((\+\+\+|---) [^\t]*)\t.*/\1/' -e "s|$here/../||") >> "$O/e3-codemod-probebackend.txt" || true
inst pb-conv "$T/probebackend" "$L/main"
inst pb-top "$here/../2026-11-29-s7/probebackend" "$L/main"

{
  echo "### When DBI loads, and the cost of the check, DBI v2 and RSQLite converted"
  R_LIBS=$(lp "$L/rsq-conv-v2" "$L/v2" "$E2DEPS") Rscript "$here/e3-when.R" 2>&1
  echo
  echo "### The same with DBI main"
  R_LIBS=$(lp "$L/rsq-conv-v2" "$L/main" "$E2DEPS") Rscript "$here/e3-when.R" 2>&1
  echo
  echo "### library(RSQLite), then dbDriver(\"SQLite\"), with DBI v2, RSQLite as is, installed against v2, in a fresh session"
  R_LIBS=$(lp "$L/rsq-top-v2" "$L/v2") Rscript -e 'suppressPackageStartupMessages(library(RSQLite)); r <- tryCatch(DBI::dbDriver("SQLite"), error = function(e) e); cat(class(r), "\n"); cat(conditionMessage(r), "\n")' 2>&1
  echo
  echo "### The same with RSQLite converted"
  R_LIBS=$(lp "$L/rsq-conv-v2" "$L/v2") Rscript -e 'suppressPackageStartupMessages(library(RSQLite)); r <- tryCatch(DBI::dbDriver("SQLite"), error = function(e) e); cat(class(r), "\n")' 2>&1
} > "$O/e3-when.txt"

{
  echo "### What extsqlite and probebackend froze"
  R_LIBS=$(lp "$L/ext-conv" "$L/rsq-conv-main" "$L/main") Rscript "$here/frozen.R" extsqlite 2>&1
  R_LIBS=$(lp "$L/pb-top" "$L/main") Rscript "$here/frozen.R" probebackend 2>&1
  R_LIBS=$(lp "$L/pb-conv" "$L/main") Rscript "$here/frozen.R" probebackend 2>&1
  echo
  for v in v2 v21add; do
    echo "### DBI $v: extsqlite (stale, at top level) with RSQLite converted, then probebackend converted"
    R_LIBS=$(lp "$L/ext-conv" "$L/rsq-conv-main" "$L/pb-conv" "$L/$v") Rscript "$here/e3-trap.R" extsqlite probebackend 2>&1
    echo
    echo "### DBI $v: probebackend converted first, then extsqlite"
    R_LIBS=$(lp "$L/ext-conv" "$L/rsq-conv-main" "$L/pb-conv" "$L/$v") Rscript "$here/e3-trap.R" probebackend extsqlite 2>&1
    echo
  done
  echo "### DBI v21add, R_DBI_BACKEND_CHECK=warn: extsqlite with RSQLite converted, then probebackend converted"
  R_DBI_BACKEND_CHECK=warn R_LIBS=$(lp "$L/ext-conv" "$L/rsq-conv-main" "$L/pb-conv" "$L/v21add") Rscript "$here/e3-trap.R" extsqlite probebackend 2>&1
  echo
  echo "### DBI v21add: probebackend as is, installed against main"
  R_LIBS=$(lp "$L/pb-top" "$L/v21add") Rscript "$here/e3-trap.R" probebackend 2>&1
  echo
  echo "### DBI v21add: extsqlite and RSQLite, both as is, installed against main"
  R_LIBS=$(lp "$L/ext-top" "$L/rsq-top-main" "$L/v21add") Rscript "$here/e3-trap.R" extsqlite 2>&1
} > "$O/e3-trap.txt"

{
  for v in v2 v21add; do
    echo "### DBI $v: namespaces unloaded and loaded between connections"
    R_LIBS=$(lp "$L/pb-conv" "$L/$v") Rscript "$here/e3-reload.R" "$L/rsq-conv-main" "$L/rsq-top-main" 2>&1
    echo
  done
  for v in v2 v21add; do
    echo "### DBI $v: probebackend as is, loaded with pkgload::load_all()"
    R_LIBS=$(lp "$L/$v") Rscript "$here/e3-loadall.R" "$here/../2026-11-29-s7/probebackend" 2>&1
    echo
  done
  echo "### DBI v2: a callr worker with RSQLite as is first on its library path"
  R_LIBS=$(lp "$L/rsq-conv-v2" "$L/v2") Rscript "$here/e3-callr.R" "$L/rsq-top-v2:$L/v2:$DEPS:$(Rscript -e 'cat(.libPaths(), sep = ":")')" 2>&1
} > "$O/e3-sessions.txt"

{
  echo "### What sf, pool and dbplyr froze"
  R_LIBS=$(lp "$L/rsq-conv-v2" "$L/v2" "$E2DEPS") Rscript "$here/frozen.R" sf pool dbplyr 2>&1
  echo
  for v in main v2 v21add; do
    echo "### DBI $v, RSQLite converted"
    R_LIBS=$(lp "$L/rsq-conv-v2" "$L/$v" "$E2DEPS") Rscript "$here/e3-users.R" 2>&1
    echo
  done
} > "$O/e3-users.txt"
