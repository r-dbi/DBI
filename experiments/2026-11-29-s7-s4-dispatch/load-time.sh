#!/bin/bash
# Backends that define their classes and methods at load time: probeload and probes7load.
# Installs them against the DBI variants main and s7m, checks them,
# loads them with other variants together with probebackend and probes7, which define theirs at top level,
# and times loading and dispatch, and reads back saved connections under another variant.
# Requires probebackend installed against main in $WORK/lib/probe-main (stale.sh)
# and probes7 installed against s7m in $WORK/lib/probes7-s7m (run-all.sh),
# and the DBI variants main, s7m, stamp and s7stamp.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-${TMPDIR:-/tmp}/s7-s4-dispatch}
L=$WORK/lib
B=${BACKENDS:-}
T=$WORK/loadtime
rm -rf "$T"
mkdir -p "$T"
cd "$T"
R CMD build --no-manual "$here/probeload" > /dev/null
R CMD build --no-manual "$here/probes7load" > /dev/null
inst() { # library, package tarball, DBI libraries
  rm -rf "$L/$1"
  mkdir -p "$L/$1"
  R_LIBS=$3${B:+:$B} R CMD INSTALL --library="$L/$1" "$2" > "$WORK/out/install-$1.txt" 2>&1
}
inst pl-main "$T"/probeload_*.tar.gz "$L/main"
inst pl-s7m "$T"/probeload_*.tar.gz "$L/s7m:$L/S7m"
inst pls7-s7m "$T"/probes7load_*.tar.gz "$L/s7m:$L/S7m"

echo "### R CMD check"
check() { # label, tarball, DBI libraries
  mkdir -p "$T/check-$1"
  (cd "$T/check-$1" && R_LIBS=$3${B:+:$B} _R_CHECK_FORCE_SUGGESTS_=false R CMD check --no-manual "$2" > "$WORK/out/check-$1.txt" 2>&1) || true
  echo "$1: $(grep -E '^Status' "$WORK/out/check-$1.txt")"
  grep -E -A4 "(WARNING|NOTE)$" "$WORK/out/check-$1.txt" || true
}
check probeload-main "$T"/probeload_*.tar.gz "$L/main"
check probeload-s7m "$T"/probeload_*.tar.gz "$L/s7m:$L/S7m"
check probes7load-s7m "$T"/probes7load_*.tar.gz "$L/s7m:$L/S7m"
echo

probe() { # header, library path
  echo "### $1"
  R_LIBS=$2${B:+:$B} Rscript "$here/load-probe.R" 2>&1 | grep -v -E 'duckdb is storing|^ℹ|^This persists'
  echo
}
probe "DBI main; probebackend and probeload installed against main" "$L/probe-main:$L/pl-main:$L/main:$L/S7m"
probe "DBI main; probeload installed against s7m" "$L/pl-s7m:$L/main:$L/S7m"
probe "DBI s7m; probebackend and probeload installed against main, probes7 and probes7load against s7m" \
  "$L/probe-main:$L/pl-main:$L/probes7-s7m:$L/pls7-s7m:$L/s7m:$L/S7m"
probe "DBI stamp; probebackend installed against main, probeload against s7m" "$L/probe-main:$L/pl-s7m:$L/stamp:$L/S7m"
probe "DBI s7stamp; probebackend and probeload installed against main, probes7 and probes7load against s7m" \
  "$L/probe-main:$L/pl-main:$L/probes7-s7m:$L/pls7-s7m:$L/s7stamp:$L/S7m"
probe "DBI s7stamp; probes7load installed against s7m, alone" "$L/pls7-s7m:$L/s7stamp:$L/S7m"

echo "### Connections saved with saveRDS() under main and read under s7m"
mkdir -p "$T/rds"
R_LIBS=$L/probe-main:$L/pl-main:$L/main:$L/S7m${B:+:$B} Rscript "$here/load-rds.R" save "$T/rds" 2>&1
R_LIBS=$L/probe-main:$L/pl-main:$L/s7m:$L/S7m${B:+:$B} Rscript "$here/load-rds.R" read "$T/rds" 2>&1
echo

echo "### Load time of each backend in seconds, DBI and S7 loaded already, ten fresh processes each, with DBI s7m"
for x in "probebackend probe-main" "probeload pl-main" "probes7 probes7-s7m" "probes7load pls7-s7m"; do
  set -- $x
  times=$(for i in 1 2 3 4 5 6 7 8 9 10; do
    R_LIBS=$L/$2:$L/s7m:$L/S7m${B:+:$B} Rscript "$here/load-time.R" "$1"
  done | sort -n | tr '\n' ' ')
  echo "$1: $times"
done
echo

echo "### Dispatch, with DBI s7m"
R_LIBS=$L/probe-main:$L/pl-main:$L/probes7-s7m:$L/pls7-s7m:$L/s7m:$L/S7m${B:+:$B} Rscript "$here/load-bench.R" 2>&1
