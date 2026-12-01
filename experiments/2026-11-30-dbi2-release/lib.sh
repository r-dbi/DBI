# Shared by the scripts of this record; sourced, not run.
# WORK holds libraries, sources and logs; DEPS is a library with the dependencies
# that the default library lacks, such as DBItest, cpp11 and bench.
WORK=${WORK:-${TMPDIR:-/tmp}/dbi2-release}
DEPS=${DEPS:-$WORK/lib/deps}
L=$WORK/lib
O=$WORK/out
# Compile in parallel; ccache, where configured, makes repeated builds cheap
export MAKEFLAGS=${MAKEFLAGS:--j4}
export CCACHE_NOHASHDIR=${CCACHE_NOHASHDIR:-true}
mkdir -p "$L" "$O" "$DEPS"
# Library path: the given libraries, then DEPS
lp() {
  local IFS=:
  echo "$*:$DEPS"
}
# Installs a package source into a library of its own: inst <library> <source> <libraries...>
inst() {
  local lib=$1 src=$2
  shift 2
  rm -rf "$L/$lib"
  mkdir -p "$L/$lib"
  R_LIBS=$(lp "$@") R CMD INSTALL --no-docs --library="$L/$lib" "$src" > "$WORK/install-$lib.log" 2>&1
}
filter() { grep -v -E 'duckdb is storing|^ℹ|^This persists' || true; }
