#!/bin/bash
# Roxygen on the packages of e2-packages.txt that use it, as is and converted,
# each loading its installed copy from e2-survey.sh, and a comparison of the outputs.
# Writes one result file per package to $WORK/e2/roxygen/results, skipping packages that have one,
# then $WORK/out/e2-roxygen.txt. Requires e2-survey.sh to have run.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib.sh"
E2DEPS=${E2DEPS:-$L/e2deps}
T=$WORK/e2
R=$T/roxygen
mkdir -p "$R/results"
pkgs=$(grep -v '^#' "$here/e2-packages.txt" | cut -d' ' -f1)
for p in $pkgs; do
  res=$R/results/$p.txt
  [ -f "$res" ] && continue
  if ! grep -q -E '^(RoxygenNote|Config/roxygen2)' "$T/orig/$p/DESCRIPTION"; then
    echo "$p: does not use roxygen" > "$res"
    continue
  fi
  st=
  for s in orig conv; do
    rm -rf "$R/$s-$p"
    cp -r "$T/$s/$p" "$R/$s-$p"
    if [ "$s" = orig ]; then lib=$L/e2orig:$L/main; else lib=$L/e2conv:$L/v2; fi
    if (cd "$R/$s-$p" && R_LIBS=$lib:$E2DEPS:$DEPS timeout 900 Rscript -e 'roxygen2::roxygenise(load_code = "installed")' > "$R/log-$s-$p.txt" 2>&1); then
      st="$st $s runs;"
    else
      st="$st $s fails ($(grep -m 1 -E 'Error|error' "$R/log-$s-$p.txt" | cut -c1-100));"
    fi
  done
  (cd "$R" && diff -ru "orig-$p/NAMESPACE" "conv-$p/NAMESPACE" > "diff-$p.txt"; diff -ru "orig-$p/man" "conv-$p/man" >> "diff-$p.txt") || true
  ns=$(cd "$R" && diff "orig-$p/NAMESPACE" "conv-$p/NAMESPACE" | grep -c '^[<>]' || true)
  man=$(cd "$R" && diff -rq "orig-$p/man" "conv-$p/man" | sed -E 's|.*/man/([^ ]*).*|\1|' | sort -u | tr '\n' ' ' || true)
  warn_orig=$(grep -h -c -E 'Warning|✖' "$R/log-orig-$p.txt" || true)
  warn=$(grep -h -c -E 'Warning|✖' "$R/log-conv-$p.txt" || true)
  inherit=$(grep -h -c '@inheritParams failed' "$R/log-conv-$p.txt" || true)
  # Rd files whose usage has arguments without documentation, as R CMD check reports them
  docs=
  for s in orig conv; do
    docs="$docs $s $(Rscript -e 'r <- tools::checkDocFiles(dir = commandArgs(TRUE)[[1]]); cat(length(r), if (length(r)) paste0("(", paste(names(r), collapse = " "), ")"))' "$R/$s-$p" 2>&1 | tail -n 1);"
  done
  echo "$p:$st NAMESPACE lines differing: $ns; man/ files differing: ${man:-none}; roxygen warnings as is $warn_orig, converted $warn, of which @inheritParams failed $inherit; Rd files with undocumented arguments:$docs" > "$res.part"
  mv "$res.part" "$res"
done
for p in $pkgs; do
  cat "$R/results/$p.txt"
done > "$O/e2-roxygen.txt"
