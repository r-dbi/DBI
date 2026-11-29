#!/bin/bash
# Runs every experiment of this record and copies the recorded output into output/.
# Usage: run-all.sh <DBI checkout> <checkout of the #794 branch>
# Takes about 30 minutes, most of it compiling RSQLite twice and running test suites.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
dbi=$(cd "$1" && pwd)
pr794=$(cd "$2" && pwd)
export WORK=${WORK:-${TMPDIR:-/tmp}/s7-795}
out=$WORK/out
mkdir -p "$out"
cd "$WORK"

Rscript -e 'for (p in c("S7", "bench", "cpp11")) if (!requireNamespace(p, quietly = TRUE)) install.packages(p)'
Rscript -e 'cat(R.version.string, "\n"); for (p in c("S7", "methods", "RSQLite", "duckdb", "DBItest", "testthat", "bench", "roxygen2")) cat(p, format(packageVersion(p)), "\n")' > "$out/versions.txt"

for v in main s7 s7-nodbi s7gen; do
  Rscript "$here/build-dbi.R" "$dbi" "$v" > "$out/build-dbi-$v.txt" 2>&1
done
Rscript "$here/build-dbi.R" "$pr794" main pr794 > "$out/build-dbi-pr794.txt" 2>&1
"$here/build-rsqlite.sh"

Rscript "$here/naming.R" > "$out/naming.txt" 2>&1
Rscript "$here/abstract.R" > "$out/abstract.txt" 2>&1
for v in main pr794 s7 s7-nodbi s7gen; do
  R_LIBS=$WORK/lib/$v Rscript "$here/installed-backends.R" > "$out/installed-backends-$v.txt" 2>&1 || true
done
"$here/probe-backend.sh" > "$out/probe-backend.txt" 2>&1
R_LIBS=$WORK/lib/s7gen Rscript "$here/generics-s7.R" > "$out/generics-s7.txt" 2>&1
Rscript "$here/s7-subclass-cache.R" > "$out/s7-subclass-cache.txt" 2>&1

for v in main s7; do
  NOT_CRAN=true R_LIBS=$WORK/lib/$v Rscript "$here/run-tests.R" DBI "$WORK/src/$v" > "$out/tests-dbi-$v.txt" 2>&1
  rm -rf "$WORK/src/RSQLite"
  tar -xzf "$WORK/dl/RSQLite_3.54.1.tar.gz" -C "$WORK/src"
  NOT_CRAN=true R_LIBS=$WORK/lib/rsqlite-$v:$WORK/lib/$v Rscript "$here/run-tests.R" RSQLite "$WORK/src/RSQLite" > "$out/tests-rsqlite-$v.txt" 2>&1
done

Rscript "$here/bench-dispatch.R" > "$out/bench-dispatch.txt" 2>&1
"$here/bench.sh" > "$out/bench-dbgetquery.txt" 2>&1

mkdir -p "$here/output"
for f in versions naming abstract installed-backends-main installed-backends-pr794 installed-backends-s7 \
  installed-backends-s7-nodbi installed-backends-s7gen probe-backend generics-s7 s7-subclass-cache \
  tests-dbi-main tests-dbi-s7 tests-rsqlite-main tests-rsqlite-s7 bench-dispatch bench-dbgetquery; do
  # Keep the record free of machine-specific paths
  case $f in
    tests-*) grep -E '^(DBI|RSQLite) |^files:' "$out/$f.txt" ;;
    *) cat "$out/$f.txt" ;;
  esac | sed -e "s|$WORK|\$WORK|g" -e "s|$HOME|~|g" > "$here/output/$f.txt"
done
for v in s7 s7gen; do
  (cd "$WORK/src" && diff -ru main "$v" | grep -v '^diff -ru' | sed -E 's/^((\+\+\+|---) [^\t]*)\t.*/\1/') > "$here/output/dbi-$v.diff" || true
done
