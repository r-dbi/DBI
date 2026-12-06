#!/bin/bash
# E2: codemod.R on the CRAN sources of the packages in e2-packages.txt, whose classes extend DBI's classes.
# For each package: the codemod, a parse of the converted source,
# installation of the source as is against DBI main and of the converted source against the 2.0.0 candidate v2,
# a probe of both under v21add, which adds a slot to DBIObject, and the test suites where they use testthat,
# run as on CRAN (NOT_CRAN=false), so that tests needing a server or credentials skip.
# Sources come from $WORK/dl/<package>_<version>.tar.gz, downloaded from CRAN or its archive if missing.
# The dependencies must be installed in E2DEPS, by default $WORK/lib/e2deps (e2-deps.R).
# Writes one result file per package to $WORK/e2/results as it goes, then $WORK/out/e2-*.txt.
# With E2_RESUME=true, it keeps earlier work and skips the packages that have a result file,
# so that a run cut short, for example by a restart, can continue.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib.sh"
prev=$here/../2026-11-29-s7
E2DEPS=${E2DEPS:-$L/e2deps}
T=$WORK/e2
if [ "${E2_RESUME:-false}" != true ]; then
  rm -rf "$T" "$L/e2orig" "$L/e2conv"
fi
mkdir -p "$T/orig" "$T/conv" "$T/logs" "$T/results" "$L/e2orig" "$L/e2conv"
# Library paths: installed copies, then DBI, then the dependencies
orig_lp() { echo "$L/e2orig:$L/$1:$E2DEPS:$DEPS"; }
conv_lp() { echo "$L/e2conv:$L/$1:$E2DEPS:$DEPS"; }

pkgs=$(grep -v '^#' "$here/e2-packages.txt" | tr ' ' '_')
for pv in $pkgs; do
  p=${pv%%_*}
  R=$T/results/$p
  if [ -f "$R.txt" ]; then
    continue
  fi
  rm -rf "$T/orig/$p" "$T/conv/$p"
  tarball=$WORK/dl/$pv.tar.gz
  if [ ! -f "$tarball" ]; then
    curl -sSfL -o "$tarball" "https://cran.r-project.org/src/contrib/$pv.tar.gz" ||
      curl -sSfL -o "$tarball" "https://cran.r-project.org/src/contrib/Archive/$p/$pv.tar.gz"
  fi
  tar -xzf "$tarball" -C "$T/orig"
  Rscript "$here/codemod.R" "$T/orig/$p" "$T/conv/$p" > "$R.codemod" 2> "$T/logs/codemod-$p.txt"
  (cd "$T" && diff -ruN -x MD5 "orig/$p" "conv/$p" > "$T/logs/diff-$p.txt") || true
  parse=$(Rscript -e 'for (f in list.files(commandArgs(TRUE), pattern = "[.][RrSsq]$", full.names = TRUE)) parse(f); cat("parses")' "$T/conv/$p/R" 2>&1 | tail -n 1)
  s=$(date +%s)
  if R_LIBS=$(orig_lp main) R CMD INSTALL --no-docs --library="$L/e2orig" "$T/orig/$p" > "$T/logs/install-orig-$p.txt" 2>&1; then
    io="installs ($(($(date +%s) - s)) s)"
  else
    io="install fails: $(grep -m 1 -E '^ERROR|error:|Error' "$T/logs/install-orig-$p.txt" | cut -c1-120)"
  fi
  s=$(date +%s)
  if R_LIBS=$(conv_lp v2) R CMD INSTALL --no-docs --library="$L/e2conv" "$T/conv/$p" > "$T/logs/install-conv-$p.txt" 2>&1; then
    ic="installs ($(($(date +%s) - s)) s)"
  else
    ic="install fails: $(grep -m 1 -E '^ERROR|error:|Error' "$T/logs/install-conv-$p.txt" | cut -c1-120)"
  fi
  {
    echo "## $p"
    echo "converted source: $parse"
    echo "as is, against main: $io"
    echo "converted, against v2: $ic"
    if [ -d "$L/e2orig/$p" ]; then
      echo "as is, installed against main, loaded with v21add: $(R_LIBS=$(orig_lp v21add) Rscript "$here/e2-probe.R" "$p" 2>&1 | tail -n 1 | cut -f2-)"
    fi
    if [ -d "$L/e2conv/$p" ]; then
      echo "converted, installed against v2, loaded with v2: $(R_LIBS=$(conv_lp v2) Rscript "$here/e2-probe.R" "$p" 2>&1 | tail -n 1 | cut -f2-)"
      echo "converted, installed against v2, loaded with v21add: $(R_LIBS=$(conv_lp v21add) Rscript "$here/e2-probe.R" "$p" 2>&1 | tail -n 1 | cut -f2-)"
    fi
    if [ -d "$T/orig/$p/tests/testthat" ]; then
      if [ -d "$L/e2orig/$p" ]; then
        NOT_CRAN=false R_LIBS=$(orig_lp main) timeout 900 Rscript "$prev/run-tests.R" "$p" "$T/orig/$p" > "$T/logs/tests-orig-$p.txt" 2>&1 || true
        echo "tests, as is with main: $(grep -E '^files:|^Error' "$T/logs/tests-orig-$p.txt" | tail -n 1)"
      fi
      if [ -d "$L/e2conv/$p" ]; then
        NOT_CRAN=false R_LIBS=$(conv_lp v2) timeout 900 Rscript "$prev/run-tests.R" "$p" "$T/conv/$p" > "$T/logs/tests-conv-$p.txt" 2>&1 || true
        echo "tests, converted with v2: $(grep -E '^files:|^Error' "$T/logs/tests-conv-$p.txt" | tail -n 1)"
      fi
    else
      echo "tests: no tests/testthat"
    fi
    echo
  } > "$R.part"
  mv "$R.part" "$R.txt"
done

printf 'package\tfiles\tmoved\twith roxygen block\tflags\n' > "$O/e2-codemod.txt"
: > "$O/e2-results.txt"
for pv in $pkgs; do
  p=${pv%%_*}
  cat "$T/results/$p.codemod" >> "$O/e2-codemod.txt"
  cat "$T/results/$p.txt" >> "$O/e2-results.txt"
done
