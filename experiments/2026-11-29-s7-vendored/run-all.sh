#!/bin/bash
# Runs every experiment of this record and copies the recorded output into output/.
# Usage: run-all.sh <DBI checkout>
# Takes about 15 minutes, most of it running test suites.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
prev=$here/../2026-11-29-s7
dbi=$(cd "$1" && pwd)
export WORK=${WORK:-${TMPDIR:-/tmp}/s7-795-vendored}
L=$WORK/lib
out=$WORK/out
rm -rf "$out"
mkdir -p "$out" "$L/S7" "$WORK/dl"
cd "$WORK"

Rscript -e 'for (p in c("S7", "bench", "callr")) if (!requireNamespace(p, quietly = TRUE)) install.packages(p)'
Rscript -e 'cat(R.version.string, "\n"); for (p in c("S7", "methods", "RSQLite", "duckdb", "DBItest", "testthat", "bench")) cat(p, format(packageVersion(p)), "\n")' > "$out/versions.txt"

# The vendored S7, its difference to S7 1.0.0, and the test suite of S7 1.0.0 against both
"$here/vendor-s7.sh" > "$out/vendor-s7.txt"
# Installed from a copy, so that the build leaves no object files in S7/
rm -rf "$WORK/S7-build"
cp -r "$here/S7" "$WORK/S7-build"
R CMD INSTALL --no-docs --library="$L/S7" "$WORK/S7-build" > "$out/install-s7.txt" 2>&1
Rscript "$here/s7-tests.R" "$WORK/upstream/full/S7/tests/testthat" > "$out/s7-tests-cran.txt" 2>&1
R_LIBS=$L/S7 Rscript "$here/s7-tests.R" "$WORK/upstream/full/S7/tests/testthat" > "$out/s7-tests-vendored.txt" 2>&1

for v in main s7v; do
  R_LIBS=$L/S7 Rscript "$here/build-dbi.R" "$dbi" "$v" > "$out/build-dbi-$v.txt" 2>&1
done

Rscript "$prev/abstract.R" > "$out/abstract-cran.txt" 2>&1
R_LIBS=$L/S7 Rscript "$prev/abstract.R" > "$out/abstract-vendored.txt" 2>&1
Rscript "$here/register-child.R" > "$out/register-child-cran.txt" 2>&1
R_LIBS=$L/S7 Rscript "$here/register-child.R" > "$out/register-child-vendored.txt" 2>&1

R_LIBS=$L/main Rscript "$prev/installed-backends.R" > "$out/installed-backends-main.txt" 2>&1 || true
R_LIBS=$L/s7v:$L/S7 Rscript "$prev/installed-backends.R" > "$out/installed-backends-s7v.txt" 2>&1 || true
"$here/probe-backends.sh" > "$out/probe-backends.txt" 2>&1
for x in main s7v; do
  R_LIBS=$L/probe-$x:$L/probes7-s7v:$L/s7v:$L/S7 Rscript "$here/s7-tools.R" > "$out/s7-tools-probe-$x.txt" 2>&1
done

# Test suites: DBI's own, and RSQLite's against the RSQLite binary
tarball=RSQLite_3.54.1.tar.gz
[ -f "dl/$tarball" ] || curl -sSfL -o "dl/$tarball" "https://cran.r-project.org/src/contrib/$tarball"
rm -rf "$WORK/src/RSQLite"
tar -xzf "dl/$tarball" -C "$WORK/src"
NOT_CRAN=true R_LIBS=$L/main Rscript "$prev/run-tests.R" DBI "$WORK/src/main" > "$out/tests-dbi-main.txt" 2>&1
NOT_CRAN=true R_LIBS=$L/s7v:$L/S7 Rscript "$prev/run-tests.R" DBI "$WORK/src/s7v" > "$out/tests-dbi-s7v.txt" 2>&1
NOT_CRAN=true R_LIBS=$L/main Rscript "$prev/run-tests.R" RSQLite "$WORK/src/RSQLite" > "$out/tests-rsqlite-main.txt" 2>&1
NOT_CRAN=true R_LIBS=$L/s7v:$L/S7 Rscript "$prev/run-tests.R" RSQLite "$WORK/src/RSQLite" > "$out/tests-rsqlite-s7v.txt" 2>&1

Rscript "$here/bench-dispatch.R" > "$out/bench-dispatch-cran.txt" 2>&1
R_LIBS=$L/S7 Rscript "$here/bench-dispatch.R" > "$out/bench-dispatch-vendored.txt" 2>&1
"$here/bench.sh" > "$out/bench-dbgetquery.txt" 2>&1

mkdir -p "$here/output"
rlib=$(Rscript -e 'cat(.libPaths()[[1]])')
for f in versions s7-tests-cran s7-tests-vendored abstract-cran abstract-vendored register-child-cran \
  register-child-vendored installed-backends-main installed-backends-s7v probe-backends s7-tools-probe-main \
  s7-tools-probe-s7v tests-dbi-main tests-dbi-s7v tests-rsqlite-main tests-rsqlite-s7v bench-dispatch-cran \
  bench-dispatch-vendored bench-dbgetquery; do
  # Keep the record free of machine-specific paths
  case $f in
    s7-tools-*) grep -v -E 'duckdb is storing|^ℹ|^This persists' "$out/$f.txt" ;;
    *) cat "$out/$f.txt" ;;
  esac | sed -e "s|$WORK|\$WORK|g" -e "s|$rlib|<R library>|g" -e "s|$HOME|~|g" > "$here/output/$f.txt"
done
(cd "$WORK/src" && diff -ru main s7v | grep -v '^diff -ru' | sed -E 's/^((\+\+\+|---) [^\t]*)\t.*/\1/') > "$here/output/dbi-s7v.diff" || true
