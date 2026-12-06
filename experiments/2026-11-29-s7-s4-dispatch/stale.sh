#!/bin/bash
# Builds the DBI variants stamp, stampi and s7stamp of stale-build-dbi.R,
# installs probebackend of the record 2026-11-29-s7 from source against each,
# and probes7 of the record 2026-11-29-s7-vendored against s7stamp,
# then connects with the RSQLite and duckdb binaries and these backends, with each reaction to a stale backend,
# and times the check.
# Requires build-dbi.R of the record 2026-11-29-s7-vendored to have run for main,
# build-dbi.R of this record for s7m, build-s7.sh, and probes7 installed against s7m in $WORK/lib/probes7-s7m.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-${TMPDIR:-/tmp}/s7-s4-dispatch}
L=$WORK/lib
B=${BACKENDS:-}
mkdir -p "$WORK/check" "$WORK/out"
rm -f "$WORK"/check/probebackend_*.tar.gz "$WORK"/check/probes7_*.tar.gz
(cd "$WORK/check" && R CMD build --no-manual "$here/../2026-11-29-s7/probebackend" > /dev/null &&
  R CMD build --no-manual "$here/../2026-11-29-s7-vendored/probes7" > /dev/null)
s7lib() { if [ "$1" = s7stamp ]; then echo ":$L/S7m"; fi; }
for v in main stamp stampi s7stamp; do
  if [ "$v" != main ]; then
    R_LIBS=$(s7lib "$v" | cut -c2-) Rscript "$here/stale-build-dbi.R" "$v" > "$WORK/out/build-dbi-$v.txt" 2>&1
    base=main
    [ "$v" = s7stamp ] && base=s7m
    (cd "$WORK/src" && diff -ru "$base" "$v" | grep -v '^diff -ru' | sed -E 's/^((\+\+\+|---) [^\t]*)\t.*/\1/') > "$WORK/out/dbi-$v.diff" || true
  fi
  rm -rf "$L/probe-$v"
  mkdir -p "$L/probe-$v"
  R_LIBS=$L/$v$(s7lib "$v")${B:+:$B} R CMD INSTALL --library="$L/probe-$v" "$WORK"/check/probebackend_*.tar.gz > "$WORK/out/install-probe-$v.txt" 2>&1
done
rm -rf "$L/probes7-s7stamp"
mkdir -p "$L/probes7-s7stamp"
R_LIBS=$L/s7stamp:$L/S7m${B:+:$B} R CMD INSTALL --library="$L/probes7-s7stamp" "$WORK"/check/probes7_*.tar.gz > "$WORK/out/install-probes7-s7stamp.txt" 2>&1

echo "### R CMD check of probebackend against the variant stamp"
(cd "$WORK/check" && R_LIBS=$L/stamp${B:+:$B} _R_CHECK_FORCE_SUGGESTS_=false R CMD check --no-manual -o "$WORK/check" probebackend_*.tar.gz > "$WORK/out/check-probebackend-stamp.txt" 2>&1) || true
grep -E "^Status|ERROR|WARNING|NOTE" "$WORK/out/check-probebackend-stamp.txt"
echo

probe() { # header, library path
  echo "### $1"
  R_LIBS=$2${B:+:$B} Rscript "$here/stale-probe.R" 2>&1 | grep -v -E 'duckdb is storing|^ℹ|^This persists'
  echo
}
for v in stamp stampi; do
  for action in error warn none; do
    R_DBI_STALE_BACKEND=$action probe "DBI variant $v, R_DBI_STALE_BACKEND=$action" "$L/probe-$v:$L/$v"
  done
done
probe "DBI variant s7stamp, backends installed against s7stamp" "$L/probe-s7stamp:$L/probes7-s7stamp:$L/s7stamp:$L/S7m"
probe "DBI variant s7stamp, probebackend installed against main, probes7 against s7m" "$L/probe-main:$L/probes7-s7m:$L/s7stamp:$L/S7m"

echo "### Cost of the check, probebackend installed against each variant"
for v in main stamp stampi s7stamp; do
  R_LIBS=$L/probe-$v:$L/$v$(s7lib "$v")${B:+:$B} Rscript "$here/stale-bench.R" 2>&1
done
