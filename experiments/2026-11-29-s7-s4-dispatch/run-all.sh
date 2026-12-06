#!/bin/bash
# Runs every experiment of this record and copies the recorded output into output/.
# Usage: [BACKENDS=<library>] run-all.sh <DBI checkout>
# BACKENDS is a library with the RSQLite, duckdb and odbc binaries, DBItest and bench,
# if they are not in the default library.
# load-more/load-more.sh also needs an ODBC driver for SQLite registered as "SQLite3".
# Takes about 35 minutes, most of it running test suites.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
vend=$here/../2026-11-29-s7-vendored
prev=$here/../2026-11-29-s7
dbi=$(cd "$1" && pwd)
export WORK=${WORK:-${TMPDIR:-/tmp}/s7-s4-dispatch}
export BACKENDS=${BACKENDS:-}
L=$WORK/lib
out=$WORK/out
rm -rf "$out"
mkdir -p "$out" "$WORK/dl" "$WORK/src" "$WORK/check"
cd "$WORK"
# Library path: the given libraries, then BACKENDS
lp() {
  local IFS=:
  echo "$*${BACKENDS:+:$BACKENDS}"
}

R_LIBS=$(lp) Rscript -e 'cat(R.version.string, "\n"); for (p in c("methods", "RSQLite", "duckdb", "DBItest", "testthat", "bench")) cat(p, format(packageVersion(p)), "\n")' > "$out/versions.txt"
git -C "$dbi" log -1 --format='DBI checkout at %h' >> "$out/versions.txt"
echo "Files outside experiments/ that differ from 225cff5: $(git -C "$dbi" diff --name-only 225cff5 HEAD -- . ':!experiments' | tr '\n' ' ')" >> "$out/versions.txt"

# The four builds of S7, and the test suite of S7 1.0.0 against each
"$here/build-s7.sh" > "$out/build-s7.txt"
for v in v m f mf; do
  R_LIBS=$(lp "$L/S7$v") Rscript -e 'cat("S7", format(packageVersion("S7")), "from", basename(dirname(find.package("S7"))), "\n")' >> "$out/versions.txt"
done
for t in S7_1.0.0.tar.gz RSQLite_3.54.1.tar.gz; do
  [ -f "dl/$t" ] || curl -sSfL -o "dl/$t" "https://cran.r-project.org/src/contrib/$t"
done
echo "ae5d0133421024da72e59a2c406fd63430cf0d74a0f833c40752b325f9875f8f  dl/S7_1.0.0.tar.gz" | sha256sum -c --quiet
rm -rf "$WORK/upstream" "$WORK/src/RSQLite"
mkdir -p "$WORK/upstream"
tar -xzf dl/S7_1.0.0.tar.gz -C "$WORK/upstream"
tar -xzf dl/RSQLite_3.54.1.tar.gz -C "$WORK/src"
for v in v m f mf; do
  R_LIBS=$(lp "$L/S7$v") Rscript "$vend/s7-tests.R" "$WORK/upstream/S7/tests/testthat" > "$out/s7-tests-S7$v.txt" 2>&1
done

# DBI variants: main and s7v as in the record 2026-11-29-s7-vendored, then s7m, s7mo and s7mr
for v in main s7v; do
  R_LIBS=$(lp "$L/S7v") Rscript "$vend/build-dbi.R" "$dbi" "$v" > "$out/build-dbi-$v.txt" 2>&1
done
for v in s7m s7mo s7mr; do
  R_LIBS=$(lp "$L/S7m") Rscript "$here/build-dbi.R" "$v" > "$out/build-dbi-$v.txt" 2>&1
done
for v in main s7v s7m s7mo s7mr; do
  R_LIBS=$(lp "$L/$v") Rscript -e 'cat("DBI", format(packageVersion("DBI")), "from", basename(dirname(find.package("DBI"))), "\n")' >> "$out/versions.txt"
done
for v in main s7m s7mo s7mr; do
  (cd "$WORK/src" && diff -ru s7v "$v" | grep -v '^diff -ru' | sed -E 's/^((\+\+\+|---) [^\t]*)\t.*/\1/') > "$out/dbi-$v.diff" || true
done

# Probes
for v in v m; do
  R_LIBS=$(lp "$L/S7$v") Rscript "$here/probe-mirror.R" > "$out/probe-mirror-S7$v.txt" 2>&1
done
"$here/foreign-copies.sh" > "$out/foreign-copies.txt" 2>&1
for x in "main S7v" "s7v S7v" "s7m S7m" "s7mo S7m" "s7mr S7m"; do
  set -- $x
  R_LIBS=$(lp "$L/$1" "$L/$2") Rscript "$here/probe-dbi.R" > "$out/probe-dbi-$1.txt" 2>&1
done
for x in "main S7v" "s7v S7v" "s7mr S7m"; do
  set -- $x
  _R_METHODS_SHOW_CHECKSUBCLASSES=true R_LIBS=$(lp "$L/$1" "$L/$2") Rscript "$here/inspect-binaries.R" > "$out/inspect-binaries-$1.txt" 2>&1
done
"$here/class-refresh.sh" > "$out/class-refresh.txt" 2>&1

# The S7 backend probes7, installed against s7v, s7m and s7mo
rm -f check/probes7_*.tar.gz
(cd check && R CMD build --no-manual "$vend/probes7" > /dev/null)
for x in "s7v S7v" "s7m S7m" "s7mo S7m"; do
  set -- $x
  rm -rf "$L/probes7-$1"
  mkdir -p "$L/probes7-$1"
  R_LIBS=$(lp "$L/$1" "$L/$2") R CMD INSTALL --library="$L/probes7-$1" check/probes7_*.tar.gz > "$out/install-probes7-$1.txt" 2>&1
done
for x in "s7v s7v S7v" "s7v s7m S7m" "s7m s7m S7m" "s7mo s7mo S7m"; do
  set -- $x
  R_LIBS=$(lp "$L/probes7-$1" "$L/$2" "$L/$3") Rscript "$here/probe-s7backend.R" > "$out/probe-s7backend-$1-$2.txt" 2>&1
done

# DBI variants that refuse backends installed against an older DBI
"$here/stale.sh" > "$out/stale.txt" 2>&1
# Backends that define their classes and methods at load time
"$here/load-time.sh" > "$out/load-time.txt" 2>&1
# What load-time.sh left untested; writes load-more-*.txt itself
"$here/load-more/load-more.sh"

# R CMD check of DBI, without tests and vignettes, for methods registered at top level and in .onLoad
for v in s7m s7mo; do
  rm -rf "check/$v"
  mkdir -p "check/$v"
  (cd "check/$v" && R_LIBS=$(lp "$L/S7m") R CMD build --no-build-vignettes --no-manual "$WORK/src/$v" > build.txt 2>&1 &&
    R_LIBS=$(lp "$L/S7m") _R_CHECK_FORCE_SUGGESTS_=false R CMD check --no-manual --ignore-vignettes --no-tests DBI_*.tar.gz > "$out/check-dbi-$v.txt" 2>&1) || true
done

# Test suites: DBI's own, and RSQLite's against the RSQLite binary
for x in "main S7v" "s7v S7v" "s7m S7m" "s7mo S7m" "s7mr S7m"; do
  set -- $x
  NOT_CRAN=true R_LIBS=$(lp "$L/$1" "$L/$2") Rscript "$prev/run-tests.R" DBI "$WORK/src/$1" > "$out/tests-dbi-$1.txt" 2>&1
  NOT_CRAN=true R_LIBS=$(lp "$L/$1" "$L/$2") Rscript "$prev/run-tests.R" RSQLite "$WORK/src/RSQLite" > "$out/tests-rsqlite-$1.txt" 2>&1
done

# Timings
for v in v m f mf; do
  R_LIBS=$(lp "$L/S7$v") Rscript "$vend/bench-dispatch.R" > "$out/bench-dispatch-S7$v.txt" 2>&1
done
for v in v f; do
  R_LIBS=$(lp "$L/S7$v") Rscript "$here/bench-pieces.R" > "$out/bench-pieces-S7$v.txt" 2>&1
done
for v in v m; do
  R_LIBS=$(lp "$L/S7$v") Rscript "$here/bench-register.R" > "$out/bench-register-S7$v.txt" 2>&1
done
"$here/bench.sh" > "$out/bench-dbgetquery.txt" 2>&1

mkdir -p "$here/output"
rm -f "$here"/output/*
rlib=$(Rscript -e 'cat(.libPaths()[[1]])')
for f in "$out"/*; do
  # Keep the record free of machine-specific paths
  grep -v -E 'duckdb is storing|^ℹ|^This persists' "$f" |
    sed -e "s|${BACKENDS:-//none//}|\$BACKENDS|g" -e "s|$WORK|\$WORK|g" -e "s|$rlib|<R library>|g" -e "s|$HOME|~|g" > "$here/output/$(basename "$f")"
done
