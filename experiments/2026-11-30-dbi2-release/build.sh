#!/bin/bash
# Builds every variant of S7 and DBI this record uses, each into a library of its own in $WORK/lib:
# S7v and S7m with build-s7.sh of the record 2026-11-29-s7-s4-dispatch,
# DBI main and s7v with build-dbi.R of the record 2026-11-29-s7-vendored,
# DBI s7m with build-dbi.R of the record 2026-11-29-s7-s4-dispatch,
# and the candidates of build-dbi2.R.
# Usage: build.sh <DBI checkout>
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib.sh"
export WORK
dbi=$(cd "$1" && pwd)
vend=$here/../2026-11-29-s7-vendored
disp=$here/../2026-11-29-s7-s4-dispatch
"$disp/build-s7.sh"
for v in main s7v; do
  R_LIBS=$L/S7v Rscript "$vend/build-dbi.R" "$dbi" "$v" > "$WORK/build-dbi-$v.log" 2>&1
done
R_LIBS=$L/S7m Rscript "$disp/build-dbi.R" s7m > "$WORK/build-dbi-s7m.log" 2>&1
for v in v2 v21add v21super v22default v22rename v22remove; do
  Rscript "$here/build-dbi2.R" "$v" > "$WORK/build-dbi-$v.log" 2>&1
done
for v in v2s7 v21s7add v21s7super v22s7default v22s7rename v22s7remove; do
  R_LIBS=$L/S7m Rscript "$here/build-dbi2.R" "$v" > "$WORK/build-dbi-$v.log" 2>&1
done
for v in main v2 v21add v21super v22default v22rename v22remove; do
  R_LIBS=$L/$v Rscript -e 'cat("DBI", format(packageVersion("DBI")), "from", basename(dirname(find.package("DBI"))), "\n")'
done
for v in s7m v2s7 v21s7add v21s7super v22s7default v22s7rename v22s7remove; do
  R_LIBS=$L/$v:$L/S7m Rscript -e 'cat("DBI", format(packageVersion("DBI")), "from", basename(dirname(find.package("DBI"))), "; S7", format(packageVersion("S7")), "from", basename(dirname(find.package("S7"))), "\n")'
done
