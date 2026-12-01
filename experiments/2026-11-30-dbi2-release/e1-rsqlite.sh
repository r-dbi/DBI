#!/bin/bash
# E1: RSQLite 3.54.1 converted to defining its classes and methods at load time with codemod.R.
# Installs the CRAN source as is (`top`) and converted (`conv`) against DBI main and the 2.0.0 candidate v2,
# loads each with the other, and runs RSQLite's test suite, which includes DBItest.
# Times loading and dispatch, runs R CMD check and roxygen.
# Writes $WORK/out/e1-*.txt. Requires the DBI variants main and v2, and $WORK/dl/RSQLite_3.54.1.tar.gz.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib.sh"
prev=$here/../2026-11-29-s7
dispatch=$here/../2026-11-29-s7-s4-dispatch
T=$WORK/e1
rm -rf "$T"
mkdir -p "$T"
cd "$T"
tar -xzf "$WORK/dl/RSQLite_3.54.1.tar.gz"
mv RSQLite top
Rscript "$here/codemod.R" "$T/top" "$T/conv" > "$O/e1-codemod.txt"
(cd "$T" && diff -ruN -x MD5 top conv | grep -v '^diff -ru' | sed -E 's/^((\+\+\+|---) [^\t]*)\t.*/\1/') > "$O/e1-rsqlite.diff" || true

for x in "top main" "top v2" "conv main" "conv v2"; do
  set -- $x
  inst "rsq-$1-$2" "$T/$1" "$L/$2"
done

{
  echo "### What each installation froze, loaded with DBI main"
  for x in top-main top-v2 conv-main conv-v2; do
    R_LIBS=$(lp "$L/rsq-$x" "$L/main") Rscript "$here/frozen.R" RSQLite
  done
  echo
  for x in "top-main main" "top-main v2" "top-v2 v2" "conv-main main" "conv-main v2" "conv-v2 v2" "conv-v2 main"; do
    set -- $x
    echo "### RSQLite $1 (source, DBI it was installed against), loaded with DBI $2"
    R_LIBS=$(lp "$L/rsq-$1" "$L/$2") Rscript "$here/probe-rsqlite.R" 2>&1
    echo
  done
  echo "### RSQLite top-v2 with DBI v2 and R_DBI_BACKEND_CHECK=warn"
  R_DBI_BACKEND_CHECK=warn R_LIBS=$(lp "$L/rsq-top-v2" "$L/v2") Rscript "$here/probe-rsqlite.R" 2>&1
  echo
  echo "### RSQLite top-v2 with DBI v2 and R_DBI_BACKEND_CHECK=none"
  R_DBI_BACKEND_CHECK=none R_LIBS=$(lp "$L/rsq-top-v2" "$L/v2") Rscript "$here/probe-rsqlite.R" 2>&1
} > "$O/e1-probe.txt"

# Test suites
for x in "top-main main" "top-v2 v2" "conv-main main" "conv-main v2" "conv-v2 v2" "conv-v2 main"; do
  set -- $x
  src=${1%%-*}
  NOT_CRAN=true R_LIBS=$(lp "$L/rsq-$1" "$L/$2") Rscript "$prev/run-tests.R" RSQLite "$T/$src" > "$O/e1-tests-$1-$2.txt" 2>&1 || true
done
NOT_CRAN=true R_DBI_BACKEND_CHECK=none R_LIBS=$(lp "$L/rsq-top-v2" "$L/v2") \
  Rscript "$prev/run-tests.R" RSQLite "$T/top" > "$O/e1-tests-top-v2-v2-none.txt" 2>&1 || true

# Load time and dispatch
{
  echo "### Load time of RSQLite in seconds, DBI loaded already, ten fresh processes each"
  for x in "top-main main" "conv-main main" "conv-v2 v2" "conv-v2 main"; do
    set -- $x
    times=$(for i in 1 2 3 4 5 6 7 8 9 10; do
      R_LIBS=$(lp "$L/rsq-$1" "$L/$2") Rscript "$dispatch/load-time.R" RSQLite
    done | sort -n | tr '\n' ' ')
    echo "RSQLite $1 with DBI $2: $times"
  done
  echo
  echo "### Dispatch, three interleaved rounds"
  for round in 1 2 3; do
    for x in "top-main main" "conv-v2 v2" "conv-v2 main"; do
      set -- $x
      echo "## Round $round: RSQLite $1 with DBI $2"
      R_LIBS=$(lp "$L/rsq-$1" "$L/$2") Rscript "$here/bench-rsqlite.R" 2>&1
    done
  done
} > "$O/e1-timing.txt"

# R CMD check, without vignettes and manual
for s in top conv; do
  mkdir -p "$T/check/build-$s"
  (cd "$T/check/build-$s" && R CMD build --no-build-vignettes --no-manual "$T/$s" > build.txt 2>&1)
done
for x in "top main" "top v2" "conv main" "conv v2"; do
  set -- $x
  rm -rf "$T/check/$1-$2"
  mkdir -p "$T/check/$1-$2"
  (cd "$T/check/$1-$2" && NOT_CRAN=true R_LIBS=$(lp "$L/$2") _R_CHECK_FORCE_SUGGESTS_=false \
    R CMD check --no-manual --ignore-vignettes "$T/check/build-$1/RSQLite_3.54.1.tar.gz" > "$O/e1-check-$1-$2.txt" 2>&1) || true
done

# Roxygen on the source as is and converted, each loading its installed copy
{
  for x in "top top-main main" "conv conv-v2 v2"; do
    set -- $x
    rm -rf "$T/rox-$1"
    cp -r "$T/$1" "$T/rox-$1"
    echo "### roxygen2::roxygenise(load_code = 'installed') on $1, with DBI $3"
    (cd "$T/rox-$1" && R_LIBS=$(lp "$L/rsq-$2" "$L/$3") Rscript -e 'cat("roxygen2", format(packageVersion("roxygen2")), "\n"); roxygen2::roxygenise(load_code = "installed")' 2>&1 | tail -n 20) || true
    echo
  done
  echo "### Differences between the two outputs, NAMESPACE and man/"
  diff -ru "$T/rox-top/NAMESPACE" "$T/rox-conv/NAMESPACE" || true
  diff -ru "$T/rox-top/man" "$T/rox-conv/man" || true
} > "$O/e1-roxygen.txt" 2>&1
