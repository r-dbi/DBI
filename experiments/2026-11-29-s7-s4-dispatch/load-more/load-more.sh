#!/bin/bash
# The parts of load-time.sh that its first run did not test:
# class unions and setOldClass(), a package that builds on a load-time backend, roxygen, DBItest,
# odbc at run time, and a stale backend loaded before a load-time one, with and without dbiDefineBackend().
# Writes $WORK/out/load-more-*.txt. Requires load-time.sh and stale.sh to have run,
# the odbc binary and RSQLite in BACKENDS, and an ODBC driver for SQLite registered as "SQLite3".
set -eu
here=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-${TMPDIR:-/tmp}/s7-s4-dispatch}
L=$WORK/lib
B=${BACKENDS:-}
O=$WORK/out
T=$WORK/loadmore
rm -rf "$T"
mkdir -p "$T"
cd "$T"
lp() {
  local IFS=:
  echo "$*${B:+:$B}"
}
inst() { # library, source, libraries...
  local lib=$1 src=$2
  shift 2
  rm -rf "$L/$lib"
  mkdir -p "$L/$lib"
  R_LIBS=$(lp "$@") R CMD INSTALL --no-docs --library="$L/$lib" "$src" > "$O/install-$lib.txt" 2>&1
}
filter() { grep -v -E 'duckdb is storing|^ℹ|^This persists' || true; }

# Unions and setOldClass(), at load time and at top level
cp -r "$here/probeunion" "$T/probeuniontop"
sed -i 's/^Package: probeunion/Package: probeuniontop/; s/defined in$/defined at/; s/^    .onLoad, with/    top level, with/' "$T/probeuniontop/DESCRIPTION"
printf 'define(topenv())\n' > "$T/probeuniontop/R/zzz.R"
inst pu-main "$here/probeunion" "$L/main"
inst put-main "$T/probeuniontop" "$L/main"
{
  for v in main s7m; do
    for p in "probeunion pu-main" "probeuniontop put-main"; do
      set -- $p
      echo "### $1 installed against main, loaded with $v"
      R_LIBS=$(lp "$L/$2" "$L/$v" "$L/S7m") Rscript "$here/load-unions.R" "$1" 2>&1 | filter
      echo
    done
  done
} > "$O/load-more-unions.txt"

# A package that builds on probeload
inst pu2-main "$here/probeuser" "$L/pl-main" "$L/main"
{
  for v in main s7m; do
    echo "### probeuser and probeload installed against main, loaded with $v"
    R_LIBS=$(lp "$L/pu2-main" "$L/pl-main" "$L/$v" "$L/S7m") Rscript "$here/load-users.R" 2>&1 | filter
    echo
  done
} > "$O/load-more-users.txt"

# Roxygen
{
  rm -rf "$T/proberoxy"
  cp -r "$here/proberoxy" "$T/proberoxy"
  echo "### roxygen2::roxygenise() with DBI main, from a source without NAMESPACE"
  (cd "$T/proberoxy" && R_LIBS=$(lp "$L/main") Rscript -e 'cat("roxygen2", format(packageVersion("roxygen2")), "\n"); roxygen2::roxygenise()' 2>&1) || true
  echo
  echo "### roxygen2::roxygenise(load_code = 'source'), which does not run .onLoad, then roxygen2::roxygenise()"
  (cd "$T/proberoxy" && R_LIBS=$(lp "$L/main") Rscript -e 'roxygen2::roxygenise(load_code = "source"); roxygen2::roxygenise()' 2>&1) || true
  echo
  echo "### Generated NAMESPACE"
  cat "$T/proberoxy/NAMESPACE"
  echo
  echo "### Generated Rd files and their aliases"
  for f in "$T"/proberoxy/man/*.Rd; do
    echo "$(basename "$f"): $(grep -o '\\alias{[^}]*}' "$f" | sed 's/\\alias{\(.*\)}/\1/' | tr '\n' ' ')"
  done
  echo
  echo "### R CMD check with DBI main"
  R CMD build --no-manual "$T/proberoxy" > /dev/null
  mkdir -p "$T/check-proberoxy"
  (cd "$T/check-proberoxy" && R_LIBS=$(lp "$L/main") _R_CHECK_FORCE_SUGGESTS_=false R CMD check --no-manual "$T"/proberoxy_*.tar.gz > "$O/check-proberoxy-main.txt" 2>&1) || true
  grep -E '^Status' "$O/check-proberoxy-main.txt"
  grep -E -A8 "(WARNING|NOTE)$" "$O/check-proberoxy-main.txt" || true
} > "$O/load-more-roxygen.txt" 2>&1

# DBItest
{
  for x in "probebackend probe-main main" "probeload pl-main main" "probebackend probe-main s7m" "probeload pl-main s7m" \
    "probes7 probes7-s7m s7m" "probes7load pls7-s7m s7m"; do
    set -- $x
    echo "### $1 with DBI $3"
    R_LIBS=$(lp "$L/$2" "$L/$3" "$L/S7m") Rscript "$here/load-dbitest.R" "$1" 2>&1 | filter
    echo
  done
} > "$O/load-more-dbitest.txt"

# odbc at run time
{
  echo "### ODBC driver manager and drivers"
  dpkg-query -W -f '${Package} ${Version}\n' unixodbc odbcinst libsqliteodbc 2>&1
  for v in main s7m stamp s7stamp; do
    echo
    echo "### DBI variant $v"
    R_LIBS=$(lp "$L/$v" "$L/S7m") Rscript "$here/load-odbc.R" 2>&1 | filter
  done
  echo
  echo "### DBI variant stamp, R_DBI_STALE_BACKEND=none"
  R_DBI_STALE_BACKEND=none R_LIBS=$(lp "$L/stamp" "$L/S7m") Rscript "$here/load-odbc.R" 2>&1 | filter
} > "$O/load-more-odbc.txt"

# A stale backend loaded before a load-time one, and dbiDefineBackend()
R_LIBS=$(lp "$L/S7m") Rscript "$here/load-more-build-dbi.R" > "$O/build-dbi-s7stamph.txt" 2>&1
for p in probeload probes7load; do
  rm -rf "$T/${p}h"
  cp -r "$here/../$p" "$T/${p}h"
  sed -i "s/^Package: $p\$/Package: ${p}h/" "$T/${p}h/DESCRIPTION"
  sed -i "s/  define_classes_and_methods(topenv())/  DBI::dbiDefineBackend(define_classes_and_methods)/; s/package = \"$p\"/package = \"${p}h\"/" "$T/${p}h/R/probe.R"
  grep -q "dbiDefineBackend" "$T/${p}h/R/probe.R"
done
inst plh-s7stamph "$T/probeloadh" "$L/s7stamph" "$L/S7m"
inst pls7h-s7stamph "$T/probes7loadh" "$L/s7stamph" "$L/S7m"
{
  run() { # header, libraries, packages
    echo "### $1"
    R_LIBS=$(lp $2) Rscript "$here/load-break.R" $3 2>&1 | filter
    echo
  }
  run "s7stamp: stale S4 backend at top level, then load-time S4 backend" "$L/probe-main $L/pl-main $L/s7stamp $L/S7m" "probebackend probeload"
  run "s7stamp: stale S7 backend at top level, then load-time S4 backend" "$L/probes7-s7m $L/pl-main $L/s7stamp $L/S7m" "probes7 probeload"
  run "s7stamp: stale S7 backend at top level, then load-time S7 backend" "$L/probes7-s7m $L/pls7-s7m $L/s7stamp $L/S7m" "probes7 probes7load"
  run "s7stamp: load-time S4 backend, then stale S7 backend" "$L/probes7-s7m $L/pl-main $L/s7stamp $L/S7m" "probeload probes7"
  run "s7stamp: load-time S7 backend, then stale S7 backend" "$L/probes7-s7m $L/pls7-s7m $L/s7stamp $L/S7m" "probes7load probes7"
  echo "### s7stamph: stale S7 backend, then load-time S4 backend without the helper, then DBI's classes restored before connecting"
  RESTORE=true R_LIBS=$(lp "$L/probes7-s7m" "$L/pl-main" "$L/s7stamph" "$L/S7m") Rscript "$here/load-break.R" probes7 probeload 2>&1 | filter
  echo
  run "s7stamph: stale S7 backend, then load-time S4 backend with dbiDefineBackend()" "$L/probes7-s7m $L/plh-s7stamph $L/s7stamph $L/S7m" "probes7 probeloadh"
  run "s7stamph: stale S7 backend, then load-time S7 backend with dbiDefineBackend()" "$L/probes7-s7m $L/pls7h-s7stamph $L/s7stamph $L/S7m" "probes7 probes7loadh"
} > "$O/load-more-break.txt"
R_LIBS=$(lp "$L/S7m") Rscript "$here/load-more-build-dbi.R" s7stamph3 > "$O/build-dbi-s7stamph3.txt" 2>&1
{
  for order in "probeunion probeload" "probeunion probeloadh" "probes7 probeunion probeloadh" "probeunion probes7 probeloadh"; do
    echo "### s7stamph, probes7 installed against s7m: $order"
    R_LIBS=$(lp "$L/pu-main" "$L/pl-main" "$L/plh-s7stamph" "$L/probes7-s7m" "$L/s7stamph" "$L/S7m") \
      Rscript "$here/load-restore.R" $order 2>&1 | filter
    echo
  done
  echo "### s7stamph3, whose stamp is 3, probes7 installed against s7stamp, whose stamp is 2: probes7 probeloadh"
  R_LIBS=$(lp "$L/plh-s7stamph" "$L/probes7-s7stamp" "$L/s7stamph3" "$L/S7m") \
    Rscript "$here/load-restore.R" probes7 probeloadh 2>&1 | filter
} > "$O/load-more-restore.txt"
