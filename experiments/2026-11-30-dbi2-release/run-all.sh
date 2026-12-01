#!/bin/bash
# Runs every experiment of this record and copies the recorded output into output/.
# Usage: run-all.sh <DBI checkout>
# Takes about two hours, most of it compiling duckdb and running test suites.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
export WORK=${WORK:-${TMPDIR:-/tmp}/dbi2-release}
. "$here/lib.sh"
export DEPS
rm -rf "$O"
mkdir -p "$O" "$WORK/dl"
cd "$WORK"

# Dependencies that the default library lacks, and the dependencies of the packages of E2
for t in S7_1.0.0.tar.gz RSQLite_3.54.1.tar.gz; do
  [ -f "dl/$t" ] || curl -sSfL -o "dl/$t" "https://cran.r-project.org/src/contrib/$t"
done
Rscript -e 'install.packages(setdiff(c("cpp11", "DBItest", "bench", "nanoarrow", "adbcdrivermanager", "adbcsqlite", "decor", "httpuv", "rvest", "pkgconfig", "gert", "gh"), rownames(installed.packages())), lib = commandArgs(TRUE)[[1]])' "$DEPS" > "$WORK/deps.log" 2>&1
grep -v '^#' "$here/e2-packages.txt" | while read -r p v; do
  [ -f "dl/${p}_$v.tar.gz" ] || curl -sSfL -o "dl/${p}_$v.tar.gz" "https://cran.r-project.org/src/contrib/${p}_$v.tar.gz" ||
    curl -sSfL -o "dl/${p}_$v.tar.gz" "https://cran.r-project.org/src/contrib/Archive/$p/${p}_$v.tar.gz"
done
Rscript "$here/e2-deps.R" "$L/e2deps" "$WORK/dl" > "$O/e2-deps.txt" 2>&1

{
  Rscript -e 'cat(R.version.string, "\n"); for (p in c("methods", "testthat", "roxygen2")) cat(p, format(packageVersion(p)), "\n")'
  R_LIBS=$DEPS Rscript -e 'for (p in c("DBItest", "cpp11", "bench")) cat(p, format(packageVersion(p)), "\n")'
  git -C "$1" log -1 --format='DBI checkout at %h'
  echo "Files outside experiments/ that differ from 225cff5: $(git -C "$1" diff --name-only 225cff5 HEAD -- . ':!experiments' | tr '\n' ' ')"
} > "$O/versions.txt"

"$here/build.sh" "$1" > "$O/build.txt" 2>&1
"$here/toys.sh"
"$here/e1-rsqlite.sh"
"$here/e3-break.sh"
"$here/e4-change.sh"
"$here/e2-survey.sh"
"$here/e2-roxygen.sh"
Rscript "$here/e5-cran.R" 2026-11-30 > "$O/e5-cran.txt" 2>&1

mkdir -p "$here/output"
rm -f "$here"/output/*
rlib=$(Rscript -e 'cat(.libPaths()[[1]])')
for f in "$O"/*; do
  # Keep the record free of machine-specific paths
  filter < "$f" |
    sed -e "s|$WORK|\$WORK|g" -e "s|$rlib|<R library>|g" -e "s|$HOME|~|g" > "$here/output/$(basename "$f")"
done
