#!/bin/bash
# Runs bench-dbgetquery.R for four combinations of DBI and RSQLite, three rounds, interleaved.
# Requires build-dbi.R (main, s7) and build-rsqlite.sh to have run.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-${TMPDIR:-/tmp}/s7-795}
L=$WORK/lib
for round in 1 2 3; do
  echo "# round $round"
  R_LIBS=$L/main Rscript "$here/bench-dbgetquery.R" "S4 DBI, RSQLite 3.53.3 binary"
  R_LIBS=$L/s7 Rscript "$here/bench-dbgetquery.R" "S7 DBI, RSQLite 3.53.3 binary"
  R_LIBS=$L/rsqlite-main:$L/main Rscript "$here/bench-dbgetquery.R" "S4 DBI, RSQLite 3.54.1 built against it"
  R_LIBS=$L/rsqlite-s7:$L/s7 Rscript "$here/bench-dbgetquery.R" "S7 DBI, RSQLite 3.54.1 built against it"
done
