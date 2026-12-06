#!/bin/bash
# Checks and installs the probe backend against each DBI variant,
# then loads each installed copy with each DBI variant.
# Requires the DBI variants built by build-dbi.R under $WORK/lib/.
set -u
here=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-${TMPDIR:-/tmp}/s7-795}
out=$WORK/out
mkdir -p "$out" "$WORK/check"
variants="main pr794 s7-nodbi s7 s7gen"

cd "$WORK/check"
R CMD build --no-manual "$here/probebackend" > /dev/null
tarball=$(ls probebackend_*.tar.gz)

for x in $variants; do
  echo "## R CMD check against DBI variant $x"
  mkdir -p "$WORK/check/$x"
  R_LIBS=$WORK/lib/$x _R_CHECK_FORCE_SUGGESTS_=false R CMD check --no-manual -o "$WORK/check/$x" "$tarball" > "$out/check-$x.txt" 2>&1
  grep -E "^Status|ERROR|WARNING|NOTE" "$out/check-$x.txt"
  rm -rf "$WORK/lib/probe-$x"
  mkdir -p "$WORK/lib/probe-$x"
  R_LIBS=$WORK/lib/$x R CMD INSTALL --library="$WORK/lib/probe-$x" "$tarball" > "$out/install-probe-$x.txt" 2>&1 || echo "install against $x failed"
done

echo
echo "## Installed against X, loaded with DBI variant Y"
for x in $variants; do
  for y in $variants; do
    printf '%s -> %s: ' "$x" "$y"
    R_LIBS=$WORK/lib/probe-$x:$WORK/lib/$y Rscript -e '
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

echo
echo "## S7 accessors on connections, installed against X, loaded with DBI variant Y"
echo "## (each in a process of its own with a time limit of 5 s)"
for x in main s7-nodbi s7; do
  for y in s7-nodbi s7; do
    for expr in 'S7::S7_inherits(con, DBI:::DBIConnection)' 'S7::prop(con, ".dbi")' \
      '{ g <- S7::new_generic("g", "x"); S7::method(g, DBI:::DBIConnection) <- function(x) "S7 method"; g(con) }'; do
      printf '%s -> %s: %s: ' "$x" "$y" "${expr:0:50}"
      R_LIBS=$WORK/lib/probe-$x:$WORK/lib/$y timeout 5 Rscript -e "
        suppressPackageStartupMessages(library(probebackend))
        con <- DBI::dbConnect(Probe())
        cat(tryCatch(deparse($expr), error = function(e) paste('error:', strtrim(conditionMessage(e), 70))))
      " 2>&1 | tr '\n' ' '
      [ "${PIPESTATUS[0]}" = 124 ] && printf 'did not return within 5 s'
      echo
    done
  done
done
