#!/bin/bash
# Builds the DBI variants stamp and stampi of stale-build-dbi.R,
# installs probebackend of the record 2026-11-29-s7 from source against each,
# then connects with the RSQLite and duckdb binaries and probebackend, with each reaction to a stale backend,
# and times the check.
# Requires build-dbi.R of the record 2026-11-29-s7-vendored to have run for main.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-${TMPDIR:-/tmp}/s7-s4-dispatch}
L=$WORK/lib
B=${BACKENDS:-}
mkdir -p "$WORK/check"
rm -f "$WORK"/check/probebackend_*.tar.gz
(cd "$WORK/check" && R CMD build --no-manual "$here/../2026-11-29-s7/probebackend" > /dev/null)
for v in main stamp stampi; do
  if [ "$v" != main ]; then
    Rscript "$here/stale-build-dbi.R" "$v" > "$WORK/out/build-dbi-$v.txt" 2>&1
    (cd "$WORK/src" && diff -ru main "$v" | grep -v '^diff -ru' | sed -E 's/^((\+\+\+|---) [^\t]*)\t.*/\1/') > "$WORK/out/dbi-$v.diff" || true
  fi
  rm -rf "$L/probe-$v"
  mkdir -p "$L/probe-$v"
  R_LIBS=$L/$v${B:+:$B} R CMD INSTALL --library="$L/probe-$v" "$WORK"/check/probebackend_*.tar.gz > "$WORK/out/install-probe-$v.txt" 2>&1
done
echo "### R CMD check of probebackend against the variant stamp"
(cd "$WORK/check" && R_LIBS=$L/stamp${B:+:$B} _R_CHECK_FORCE_SUGGESTS_=false R CMD check --no-manual -o "$WORK/check" probebackend_*.tar.gz > "$WORK/out/check-probebackend-stamp.txt" 2>&1) || true
grep -E "^Status|ERROR|WARNING|NOTE" "$WORK/out/check-probebackend-stamp.txt"
echo

for v in stamp stampi; do
  for action in error warn none; do
    echo "### DBI variant $v, R_DBI_STALE_BACKEND=$action"
    R_DBI_STALE_BACKEND=$action R_LIBS=$L/probe-$v:$L/$v${B:+:$B} Rscript "$here/stale-probe.R" 2>&1 |
      grep -v -E 'duckdb is storing|^ℹ|^This persists'
    echo
  done
done
echo "### Cost of the check, probebackend installed against each variant"
for v in main stamp stampi; do
  R_LIBS=$L/probe-$v:$L/$v${B:+:$B} Rscript "$here/stale-bench.R" 2>&1
done
