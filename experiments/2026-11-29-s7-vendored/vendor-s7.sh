#!/bin/bash
# Compares the vendored, adapted S7 in S7/ with the CRAN source tarball of S7 1.0.0
# and writes the difference to S7.diff.
# S7/ holds only what installing needs: DESCRIPTION, LICENSE, NAMESPACE, R/ and src/,
# plus LICENSE.md with the MIT license text that LICENSE refers to.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-${TMPDIR:-/tmp}/s7-795-vendored}
tarball=S7_1.0.0.tar.gz
mkdir -p "$WORK/dl"
[ -f "$WORK/dl/$tarball" ] || curl -sSfL -o "$WORK/dl/$tarball" "https://cran.r-project.org/src/contrib/$tarball"
echo "ae5d0133421024da72e59a2c406fd63430cf0d74a0f833c40752b325f9875f8f  $WORK/dl/$tarball" | sha256sum -c --quiet
rm -rf "$WORK/upstream"
mkdir -p "$WORK/upstream/full" "$WORK/upstream/cmp/S7-1.0.0" "$WORK/upstream/cmp/S7"
tar -xzf "$WORK/dl/$tarball" -C "$WORK/upstream/full"
(cd "$WORK/upstream/full/S7" && cp -r DESCRIPTION LICENSE NAMESPACE R "$WORK/upstream/cmp/S7-1.0.0/" &&
  mkdir "$WORK/upstream/cmp/S7-1.0.0/src" && cp src/*.c src/*.h "$WORK/upstream/cmp/S7-1.0.0/src/")
(cd "$here/S7" && cp -r DESCRIPTION LICENSE NAMESPACE R "$WORK/upstream/cmp/S7/" &&
  mkdir "$WORK/upstream/cmp/S7/src" && cp src/*.c src/*.h "$WORK/upstream/cmp/S7/src/")
cd "$WORK/upstream/cmp"
diff -ruN S7-1.0.0 S7 | sed -E 's/^((\+\+\+|---) [^\t]*)\t.*/\1/' > "$here/S7.diff" || true
diffstat "$here/S7.diff" 2>/dev/null || grep -c '^+++' "$here/S7.diff"
