#!/bin/bash
# Installs RSQLite 3.54.1 from the CRAN source tarball against the DBI variants main and s7,
# into $WORK/lib/rsqlite-<variant>.
set -eu
WORK=${WORK:-${TMPDIR:-/tmp}/s7-795}
mkdir -p "$WORK/dl"
cd "$WORK/dl"
# The source tarball from CRAN itself:
# download.packages() with the P3M repository returns a binary under the source name.
tarball=RSQLite_3.54.1.tar.gz
[ -f $tarball ] || curl -sSfLO https://cran.r-project.org/src/contrib/$tarball
for v in main s7; do
  rm -rf "$WORK/lib/rsqlite-$v"
  mkdir -p "$WORK/lib/rsqlite-$v"
  R_LIBS=$WORK/lib/$v MAKEFLAGS=-j4 R CMD INSTALL --no-docs --library="$WORK/lib/rsqlite-$v" "$tarball" > "$WORK/out/build-rsqlite-$v.txt" 2>&1
  tail -1 "$WORK/out/build-rsqlite-$v.txt"
done
