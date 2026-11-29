#!/bin/bash
# Checks and installs the minimal backends against the DBI variants,
# then loads each installed copy with each variant.
# - probebackend: the S4 backend of the record 2026-11-29-s7, against main and s7v;
# - probes7: an S7 backend whose classes extend DBI's S7 classes, against s7v only,
#   because main has no S7 classes to extend.
# Requires build-dbi.R to have run for main and s7v, and the vendored S7 in $WORK/lib/S7.
set -u
here=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-${TMPDIR:-/tmp}/s7-795-vendored}
L=$WORK/lib
out=$WORK/out
mkdir -p "$out" "$WORK/check"

cd "$WORK/check"
rm -f probebackend_*.tar.gz probes7_*.tar.gz
R CMD build --no-manual "$here/../2026-11-29-s7/probebackend" > /dev/null
R CMD build --no-manual "$here/probes7" > /dev/null

for x in main s7v; do
  for p in probebackend probes7; do
    [ "$p/$x" = probes7/main ] && continue
    echo "## R CMD check of $p against DBI variant $x"
    R_LIBS=$L/$x:$L/S7 _R_CHECK_FORCE_SUGGESTS_=false R CMD check --no-manual -o "$WORK/check" ${p}_*.tar.gz > "$out/check-$p-$x.txt" 2>&1
    grep -E "^Status|ERROR|WARNING|NOTE" "$out/check-$p-$x.txt"
  done
  rm -rf "$L/probe-$x"
  mkdir -p "$L/probe-$x"
  R_LIBS=$L/$x:$L/S7 R CMD INSTALL --library="$L/probe-$x" probebackend_*.tar.gz > "$out/install-probe-$x.txt" 2>&1 || echo "install of probebackend against $x failed"
done
rm -rf "$L/probes7-s7v"
mkdir -p "$L/probes7-s7v"
R_LIBS=$L/s7v:$L/S7 R CMD INSTALL --library="$L/probes7-s7v" probes7_*.tar.gz > "$out/install-probes7-s7v.txt" 2>&1 || echo "install of probes7 against s7v failed"

echo
echo "## probebackend installed against X, loaded with DBI variant Y"
for x in main s7v; do
  for y in main s7v; do
    printf '%s -> %s: ' "$x" "$y"
    R_LIBS=$L/probe-$x:$L/$y:$L/S7 Rscript -e '
      r <- tryCatch({
        suppressPackageStartupMessages(library(probebackend))
        con <- DBI::dbConnect(Probe())
        q <- DBI::dbGetQuery(con, "SELECT 1")$a
        s <- probe_dbi_state(con)
        paste0("dbGetQuery()=", q, "; is()=", methods::is(con, "DBIConnection"),
          "; attr=", s[["attr"]], "; @=", strtrim(s[["at"]], 60))
      }, error = function(e) paste("error:", conditionMessage(e)))
      cat(r, "\n")
    ' 2>&1 | tr '\n' ' '
    echo
  done
done
