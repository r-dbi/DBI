#!/bin/bash
# E4: changing DBI's classes after 2.0.0, with backends installed once against v2 or v2s7 and never reinstalled.
# S4: RSQLite converted, under v21add, v21super, v22default, v22rename and v22remove,
# and under the S7 variants of DBI, which move DBI's classes to S7.
# S7: the S7 probe backend probes7 of the record 2026-11-29-s7-vendored, converted with codemod.R and as is.
# Objects saved with saveRDS() under one version and read under the next.
# Writes $WORK/out/e4-*.txt. Requires e1-rsqlite.sh to have run.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib.sh"
prev=$here/../2026-11-29-s7
disp=$here/../2026-11-29-s7-s4-dispatch
T=$WORK/e4
rm -rf "$T"
mkdir -p "$T/rds"
Rscript "$here/codemod.R" "$here/../2026-11-29-s7-vendored/probes7" "$T/probes7" > "$O/e4-codemod-probes7.txt"
(cd "$T" && diff -ruN "$here/../2026-11-29-s7-vendored/probes7" probes7 | grep -v '^diff -ru' |
  sed -E -e 's/^((\+\+\+|---) [^\t]*)\t.*/\1/' -e "s|$here/../||") >> "$O/e4-codemod-probes7.txt" || true
inst ps7-conv "$T/probes7" "$L/v2s7" "$L/S7m"
inst ps7-top "$here/../2026-11-29-s7-vendored/probes7" "$L/v2s7" "$L/S7m"
s4() { R_LIBS=$(lp "$L/$1" "$L/$2") Rscript "$here/e4-probe.R" RSQLite "${@:3}" 2>&1 || true; }
s7() { R_LIBS=$(lp "$L/$1" "$L/$2" "$L/S7m") Rscript "$here/e4-probe.R" "${@:3}" 2>&1 || true; }

{
  echo "### RSQLite converted, installed against v2, under each S4 variant"
  for v in v2 v21add v21super v22default v22rename v22remove; do
    s4 rsq-conv-v2 "$v"
  done
  echo
  echo "### Saved under v2, read under v21add"
  s4 rsq-conv-v2 v2 save "$T/rds/s4-v2.rds"
  s4 rsq-conv-v2 v21add read "$T/rds/s4-v2.rds"
  echo
  echo "### Saved under main with RSQLite as is, read under v2 and v21add with RSQLite converted"
  s4 rsq-top-main main save "$T/rds/s4-main-top.rds"
  for v in v2 v21add; do
    s4 rsq-conv-v2 "$v" read "$T/rds/s4-main-top.rds"
  done
  echo
  echo "### Saved under v21add, read under the 2.2.0 variants"
  s4 rsq-conv-v2 v21add save "$T/rds/s4-v21add.rds"
  for v in v22default v22rename v22remove; do
    s4 rsq-conv-v2 "$v" read "$T/rds/s4-v21add.rds"
  done
  echo
  echo "### RSQLite as is, installed against main, with R_DBI_BACKEND_CHECK=none"
  for v in v21add v21super; do
    R_DBI_BACKEND_CHECK=none s4 rsq-top-main "$v"
  done
} > "$O/e4-s4.txt"

{
  echo "### RSQLite converted, installed against v2 (S4), under the S7 variants"
  for v in v2s7 v21s7add v21s7super v22s7default v22s7rename v22s7remove; do
    R_LIBS=$(lp "$L/rsq-conv-v2" "$L/$v" "$L/S7m") Rscript "$here/e4-probe.R" RSQLite 2>&1
  done
  echo
  echo "### probes7 converted, installed against v2s7, under each S7 variant"
  for v in v2s7 v21s7add v21s7super v22s7default v22s7rename v22s7remove; do
    s7 ps7-conv "$v" probes7
  done
  echo
  echo "### Definitions of DBI's classes in the class cache, with probes7 converted"
  for v in v21s7add v21s7super; do
    R_LIBS=$(lp "$L/ps7-conv" "$L/$v" "$L/S7m") Rscript "$here/e4-cache.R" 2>&1 || true
  done
  echo
  echo "### probes7 as is, installed against v2s7, under v2s7 and v21s7add"
  for v in v2s7 v21s7add; do
    s7 ps7-top "$v" probes7
  done
  echo
  echo "### The same with R_DBI_BACKEND_CHECK=none"
  for v in v2s7 v21s7add; do
    R_DBI_BACKEND_CHECK=none s7 ps7-top "$v" probes7
  done
  echo
  echo "### probes7 converted: saved under v21s7add, read under the 2.2.0 variants"
  s7 ps7-conv v21s7add probes7 save "$T/rds/s7-v21s7add.rds"
  for v in v22s7default v22s7rename v22s7remove; do
    s7 ps7-conv "$v" probes7 read "$T/rds/s7-v21s7add.rds"
  done
} > "$O/e4-s7.txt"

# RSQLite's test suite, which includes DBItest, against the converted RSQLite installed against v2
for v in v21add v21super v22default v22rename v22remove; do
  NOT_CRAN=true R_LIBS=$(lp "$L/rsq-conv-v2" "$L/$v") Rscript "$prev/run-tests.R" RSQLite "$WORK/e1/conv" > "$O/e4-tests-$v.txt" 2>&1 || true
done
for v in v2s7 v21s7add v21s7super; do
  NOT_CRAN=true R_LIBS=$(lp "$L/rsq-conv-v2" "$L/$v" "$L/S7m") Rscript "$prev/run-tests.R" RSQLite "$WORK/e1/conv" > "$O/e4-tests-$v.txt" 2>&1 || true
done

{
  echo "### Load time in seconds, DBI (and S7 where present) loaded already, ten fresh processes each"
  for x in "RSQLite rsq-conv-v2 v2" "RSQLite rsq-conv-v2 v21add" "RSQLite rsq-conv-v2 v21s7add" "probes7 ps7-top v2s7" "probes7 ps7-conv v2s7" "probes7 ps7-conv v21s7add"; do
    set -- $x
    times=$(for i in 1 2 3 4 5 6 7 8 9 10; do
      R_DBI_BACKEND_CHECK=none R_LIBS=$(lp "$L/$2" "$L/$3" "$L/S7m") Rscript "$disp/load-time.R" "$1"
    done | sort -n | tr '\n' ' ')
    echo "$1 ($2) with DBI $3: $times"
  done
} > "$O/e4-load-time.txt"
