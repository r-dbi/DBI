#!/bin/bash
# Builds four copies of S7 from the vendored, adapted S7 of the record 2026-11-29-s7-vendored
# and installs each into a library of its own in $WORK/lib:
# - S7v:  the vendored S7 as is;
# - S7m:  with S7-s4-dispatch.diff, `method<-` on a generic made with S4_generic()
#         also registers the method with S4;
# - S7f:  with S7-fast-dispatch.diff, the dispatch vector of an argument is computed in C
#         for base types, S3 and S7 objects, and cached in C for S4 objects;
# - S7mf: with both.
# The vendored S7 itself is not changed.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
vendored=$here/../2026-11-29-s7-vendored/S7
WORK=${WORK:-${TMPDIR:-/tmp}/s7-s4-dispatch}
for v in v m f mf; do
  src=$WORK/S7-build/S7$v
  rm -rf "$src"
  mkdir -p "$WORK/S7-build"
  cp -r "$vendored" "$src"
  case $v in
    m) patches=S7-s4-dispatch.diff ;;
    f) patches=S7-fast-dispatch.diff ;;
    mf) patches="S7-s4-dispatch.diff S7-fast-dispatch.diff" ;;
    *) patches= ;;
  esac
  for p in $patches; do
    patch -s -p1 -d "$src" < "$here/$p"
  done
  rm -rf "$WORK/lib/S7$v"
  mkdir -p "$WORK/lib/S7$v"
  R CMD INSTALL --no-docs --library="$WORK/lib/S7$v" "$src" > "$WORK/install-S7$v.txt" 2>&1
  echo "S7$v: $(tail -n 1 "$WORK/install-S7$v.txt")${patches:+ with $patches}"
done
