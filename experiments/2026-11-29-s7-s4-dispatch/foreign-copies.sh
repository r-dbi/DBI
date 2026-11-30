#!/bin/bash
# S4 copies that one package makes for another package's generic at its own installation.
# Builds two tiny packages in $WORK/foreign, each installed with the same build of S7:
# - pkgG: an S7 generic g() made available as an S4 generic with S4_generic();
# - pkgH: an S4 class H and, at top level, `method(g, getClass("H")) <-`, with S7_on_load() in its .onLoad.
# Then changes and removes that method in a session, with S7v and S7m.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-${TMPDIR:-/tmp}/s7-s4-dispatch}
F=$WORK/foreign
rm -rf "$F"
mkdir -p "$F/src/pkgG/R" "$F/src/pkgH/R"
printf 'Package: pkgG\nVersion: 1.0\nTitle: Probe\nDescription: Probe.\nLicense: MIT\nImports: methods, S7\n' > "$F/src/pkgG/DESCRIPTION"
printf 'import(methods)\nimport(S7)\nexport(g)\n' > "$F/src/pkgG/NAMESPACE"
cat > "$F/src/pkgG/R/g.R" <<'EOR'
S4_generic(new_generic("g", "x"))
.onLoad <- function(libname, pkgname) S7::S7_on_load()
EOR
printf 'Package: pkgH\nVersion: 1.0\nTitle: Probe\nDescription: Probe.\nLicense: MIT\nImports: methods, S7, pkgG\n' > "$F/src/pkgH/DESCRIPTION"
printf 'import(methods)\nimport(S7)\nimportFrom(pkgG, g)\nexportClasses(H)\n' > "$F/src/pkgH/NAMESPACE"
cat > "$F/src/pkgH/R/h.R" <<'EOR'
setClass("H", representation(x = "numeric"))
method(g, getClass("H")) <- function(x, ...) "pkgH's method, frozen at installation"
.onLoad <- function(libname, pkgname) S7::S7_on_load()
EOR
for v in v m; do
  mkdir -p "$F/lib-$v"
  R_LIBS=$WORK/lib/S7$v R CMD INSTALL --no-docs --library="$F/lib-$v" "$F/src/pkgG" > "$F/install-pkgG-$v.txt" 2>&1
  R_LIBS=$F/lib-$v:$WORK/lib/S7$v R CMD INSTALL --no-docs --library="$F/lib-$v" "$F/src/pkgH" > "$F/install-pkgH-$v.txt" 2>&1
  echo "## pkgG and pkgH installed and loaded with S7$v"
  R_LIBS=$F/lib-$v:$WORK/lib/S7$v Rscript "$here/foreign-copies-check.R" 2>&1
  echo
done
