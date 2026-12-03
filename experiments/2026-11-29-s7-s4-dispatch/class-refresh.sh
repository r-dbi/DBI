#!/bin/bash
# What an installed package freezes of a superclass from another package,
# and whether the superclass's package can refresh it at load time.
# Builds three tiny packages in $WORK/refresh:
# - pkgA 1.0: virtual class A with slot x;
# - pkgB: class B contains A, installed against pkgA 1.0 and then never reinstalled;
# - pkgA 2.0: A gains slot y with a prototype and a new superclass Base;
#   its .onLoad registers a hook for pkgB's onLoad that refreshes B's definition
#   when the environment variable PKGA_REFRESH is "true".
# Then loads pkgB against each pkgA in fresh processes and runs class-refresh-check.R.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-${TMPDIR:-/tmp}/s7-s4-dispatch}
R=$WORK/refresh
rm -rf "$R"
mkdir -p "$R/src" "$R/lib-a1" "$R/lib-a2" "$R/lib-b"

pkg() { # name version
  mkdir -p "$R/src/$1-$2/R"
  printf 'Package: %s\nVersion: %s\nTitle: Probe\nDescription: Probe.\nLicense: MIT\nImports: methods%s\n' \
    "$1" "$2" "$3" > "$R/src/$1-$2/DESCRIPTION"
}

pkg pkgA 1.0 ""
cat > "$R/src/pkgA-1.0/R/a.R" <<'EOR'
setClass("A", representation("VIRTUAL", x = "numeric"))
EOR
printf 'import(methods)\nexportClasses(A)\n' > "$R/src/pkgA-1.0/NAMESPACE"

pkg pkgA 2.0 ""
cp "$here/class-refresh-pkgA2.R" "$R/src/pkgA-2.0/R/a.R"
printf 'import(methods)\nexportClasses(A, Base)\nexport(refresh_subclass)\n' > "$R/src/pkgA-2.0/NAMESPACE"

pkg pkgB 1.0 ", pkgA"
cat > "$R/src/pkgB-1.0/R/b.R" <<'EOR'
setClass("B", contains = "A", representation(z = "logical"), prototype(z = TRUE))
new_B <- function() new("B", x = 1)
EOR
printf 'import(methods)\nimportClassesFrom(pkgA, A)\nexportClasses(B)\nexport(new_B)\n' > "$R/src/pkgB-1.0/NAMESPACE"

R CMD INSTALL --no-docs --library="$R/lib-a1" "$R/src/pkgA-1.0" > "$R/install-a1.txt" 2>&1
R CMD INSTALL --no-docs --library="$R/lib-a2" "$R/src/pkgA-2.0" > "$R/install-a2.txt" 2>&1
R_LIBS=$R/lib-a1 R CMD INSTALL --no-docs --library="$R/lib-b" "$R/src/pkgB-1.0" > "$R/install-b.txt" 2>&1

for a in a1 a2; do
  for refresh in false true; do
    [ "$a/$refresh" = a1/true ] && continue
    echo "## pkgB installed against pkgA 1.0, loaded with pkgA ${a#a}.0, PKGA_REFRESH=$refresh"
    PKGA_REFRESH=$refresh _R_METHODS_SHOW_CHECKSUBCLASSES=true R_LIBS=$R/lib-b:$R/lib-$a \
      Rscript "$here/class-refresh-check.R" 2>&1
    echo
  done
done
