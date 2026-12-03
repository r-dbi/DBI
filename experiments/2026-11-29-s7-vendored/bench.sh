#!/bin/bash
# Runs bench-dbgetquery.R of the record 2026-11-29-s7 with the RSQLite binary
# and the DBI variants main and s7v, three rounds, interleaved.
# With s7v, dbGetQuery() finds DBI's S7 method for DBIConnection through the S4 default method.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-${TMPDIR:-/tmp}/s7-795-vendored}
L=$WORK/lib
for round in 1 2 3; do
  echo "# round $round"
  R_LIBS=$L/main Rscript "$here/../2026-11-29-s7/bench-dbgetquery.R" "S4 DBI, RSQLite binary"
  R_LIBS=$L/s7v:$L/S7 Rscript "$here/../2026-11-29-s7/bench-dbgetquery.R" "S7 DBI (s7v), RSQLite binary"
done
