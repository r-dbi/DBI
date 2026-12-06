#!/bin/bash
# Times DBI's dbGetQuery() with the DBI variants main, s7v, s7m and s7mo, three rounds, interleaved:
# without a database (bench-dbi-dispatch.R), and on RSQLite with the RSQLite binary
# (bench-dbgetquery.R of the record 2026-11-29-s7).
# main and s7v run with the vendored S7, s7m and s7mo with the S7 with S7-s4-dispatch.diff.
# Requires the RSQLite binary on the library path given as BACKENDS (default: none, the default library).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-${TMPDIR:-/tmp}/s7-s4-dispatch}
L=$WORK/lib
B=${BACKENDS:-}
for script in "$here/bench-dbi-dispatch.R" "$here/../2026-11-29-s7/bench-dbgetquery.R"; do
  echo "## $(basename "$script")"
  for round in 1 2 3; do
    echo "# round $round"
    for x in "main S7v" "s7v S7v" "s7m S7m" "s7mo S7m"; do
      set -- $x
      R_LIBS=$L/$1:$L/$2${B:+:$B} Rscript "$script" "DBI variant $1, RSQLite binary"
    done
  done
done
