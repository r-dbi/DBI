#!/bin/sh
# Installs backends against DBI without the `.dbi` slot, then DBI with it, and records what works and what fails.
# Each R step runs in a fresh process, against a private library that holds DBI and the backends.
# Usage: run-all.sh [DBI checkout]
# OLD_REF and NEW_REF name the DBI commits; WORK the scratch directory, emptied first.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
CHECKOUT=$(cd "${1:-$HERE/../..}" && pwd)
OLD_REF=${OLD_REF:-225cff577ca41bf09968f9d4b95b5db1fbaaa2f5}
NEW_REF=${NEW_REF:-e8769adc838566e8ccdd011a552b58517b859a1d}
WORK=${WORK:-${TMPDIR:-/tmp}/dbi-oldbackend/work}
OUT=$HERE/output
LIB=$WORK/lib

rm -rf "$WORK"
mkdir -p "$LIB" "$WORK/src" "$WORK/rds" "$WORK/logs" "$OUT"
rm -f "$OUT"/*.txt

# The private library comes first; the default libraries still provide DBI's and RSQLite's dependencies.
R_LIBS=$LIB
export R_LIBS

R_USER_LIB=$(Rscript -e 'cat(path.expand(Sys.getenv("R_LIBS_USER")))')
R_HOME_DIR=$(Rscript -e 'cat(R.home())')

# Replaces the paths of this machine by placeholders, matched as fixed strings and skipping empty ones,
# and strips the trailing padding that R prints after paths, which depends on their length.
redact() {
  REDACT_LIB=$LIB REDACT_WORK=$WORK REDACT_CHECKOUT=$CHECKOUT \
    REDACT_USER_LIB=$R_USER_LIB REDACT_R_HOME=$R_HOME_DIR REDACT_HOME=$HOME \
    perl -pe '
      BEGIN {
        @pairs = (
          [$ENV{REDACT_LIB}, "<lib>"],
          [$ENV{REDACT_WORK}, "<work>"],
          [$ENV{REDACT_CHECKOUT}, "<DBI checkout>"],
          [$ENV{REDACT_USER_LIB}, "<user library>"],
          [$ENV{REDACT_R_HOME}, "<R home>"],
          [$ENV{REDACT_HOME}, "~"],
        );
      }
      for my $p (@pairs) {
        s/\Q$p->[0]\E/$p->[1]/g if length $p->[0];
      }
      s{/tmp/Rtmp[A-Za-z0-9]*}{<tempdir>}g;
      s{<environment: 0x[0-9a-f]*>}{<environment>}g;
      s{[ \t]+$}{};
    '
}

log() {
  echo "$*" | tee -a "$OUT/install-log.txt"
}

# Installs DBI at a commit, built with R CMD build as a user's installation would be,
# with the commit recorded as RemoteSha in DESCRIPTION.
install_dbi() {
  sha=$(git -C "$CHECKOUT" rev-parse "$1")
  dir=$WORK/src/DBI-$sha
  rm -rf "$dir"
  mkdir -p "$dir"
  git -C "$CHECKOUT" archive --format=tar "$sha" -- . ':(exclude)experiments' | tar -x -C "$dir"
  echo "RemoteSha: $sha" >>"$dir/DESCRIPTION"
  (cd "$WORK/src" && R CMD build --no-build-vignettes --no-manual "$dir" >"$WORK/logs/build-DBI-$sha.txt" 2>&1)
  tarball=$(ls "$WORK/src"/DBI_*.tar.gz)
  R CMD INSTALL --no-docs "$tarball" >"$WORK/logs/install-DBI-$sha.txt" 2>&1
  rm -f "$tarball"
  log "Installed DBI at $(echo "$sha" | cut -c1-7) ($2)."
}

install_backends() {
  R CMD INSTALL --no-docs "$HERE/minibackend" >"$WORK/logs/install-minibackend-$1.txt" 2>&1
  log "Installed minibackend from source ($2)."
  R CMD INSTALL --no-docs "$WORK/src"/RSQLite_*.tar.gz >"$WORK/logs/install-RSQLite-$1.txt" 2>&1
  log "Installed RSQLite from the CRAN source tarball $(basename "$WORK/src"/RSQLite_*.tar.gz) ($2)."
}

install_minicopy() {
  R CMD INSTALL --no-docs "$HERE/minicopy" >"$WORK/logs/install-minicopy-$1.txt" 2>&1
  log "Installed minicopy from source ($2)."
}

step() {
  log ""
  log "$1"
}

run() {
  out=$1
  shift
  Rscript "$@" 2>&1 | redact >"$OUT/$out"
  log "Wrote output/$out."
}

Rscript -e 'download.packages("RSQLite", "'"$WORK/src"'", repos = "https://cloud.r-project.org", type = "source")' \
  >"$WORK/logs/download-RSQLite.txt" 2>&1

step "Step 1 and 2: the old DBI, and backends installed against it."
install_dbi "$OLD_REF" "old DBI, without the .dbi slot"
install_backends old "against the old DBI"
install_minicopy old "against the old DBI"
run versions-1-old-dbi.txt "$HERE/versions.R"
run save-objects.txt "$HERE/save-objects.R" "$WORK/rds"
run probe-1-old-dbi-old-backends.txt "$HERE/probe.R" "$WORK/rds"

step "Step 3 and 4: the refreshed DBI over it, backends not reinstalled."
install_dbi "$NEW_REF" "refreshed DBI, with the .dbi slot"
run versions-2-new-dbi.txt "$HERE/versions.R"
run probe-2-new-dbi-old-backends.txt "$HERE/probe.R" "$WORK/rds"

step "Step 5: backends reinstalled against the refreshed DBI, minicopy not yet."
install_backends new "against the refreshed DBI"
run versions-3-new-dbi-reinstalled.txt "$HERE/versions.R"
run probe-3-new-dbi-new-backends.txt "$HERE/probe.R" "$WORK/rds"

step "Step 6: the old DBI again, backends and minicopy installed against the refreshed DBI."
install_minicopy new "against the refreshed DBI"
install_dbi "$OLD_REF" "old DBI, without the .dbi slot"
run versions-4-old-dbi-again.txt "$HERE/versions.R"
run probe-4-old-dbi-new-backends.txt "$HERE/probe.R" "$WORK/rds"

# Warnings and errors from R in the installations, not from the compiler;
# the logs in $WORK/logs hold them in full.
grep -h -E -A3 "^(Warning|Error)" "$WORK"/logs/install-*.txt | redact >"$OUT/install-r-warnings.txt" || true
log ""
log "Lines of R warnings or errors during installation: $(grep -c . "$OUT/install-r-warnings.txt" || true)."
[ -s "$OUT/install-r-warnings.txt" ] || rm -f "$OUT/install-r-warnings.txt"
