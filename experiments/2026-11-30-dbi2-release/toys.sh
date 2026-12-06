#!/bin/bash
# The toy packages of toys/: codemod.R on each, installation as is against main and converted against v2,
# roxygen on both, and a probe of the converted package under v21add.
# s7noreg, s7colon and s7alias are installed as is against v2s7 and loaded with the S7 candidates, to probe the backend check.
# cmtab has a tab in its .onLoad, and cmassign defines .onLoad with assign(); both are converted and loaded.
# Writes $WORK/out/toys.txt.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib.sh"
T=$WORK/toys
rm -rf "$T"
mkdir -p "$T/orig" "$T/conv"
{
  for p in cmlambda cmoneline; do
    echo "### $p"
    cp -r "$here/toys/$p" "$T/orig/"
    # The toys have no NAMESPACE yet; roxygen writes it from the source as is
    (cd "$T/orig/$p" && R_LIBS=$(lp "$L/main") Rscript -e 'roxygen2::roxygenise()' > "$T/rox-init-$p.txt" 2>&1)
    Rscript "$here/codemod.R" "$T/orig/$p" "$T/conv/$p"
    echo "--- .onLoad and moved definitions, converted"
    cat "$T/conv/$p"/R/aaa.R
    inst "toy-$p-orig" "$T/orig/$p" "$L/main" && echo "as is: installs against main"
    inst "toy-$p-conv" "$T/conv/$p" "$L/v2" && echo "converted: installs against v2"
    echo "--- converted, loaded with v21add"
    R_LIBS=$(lp "$L/toy-$p-conv" "$L/v21add") Rscript -e '
      p <- commandArgs(TRUE)[[1]]
      suppressPackageStartupMessages(loadNamespace(p))
      cat(".onLoad ran:", isTRUE(getOption(paste0(p, ".loaded"))), "\n")
      for (cl in methods::getClasses(asNamespace(p))) cat("slots of", cl, ":", names(methods::getClass(cl)@slots), "\n")
      DBI:::check_backends()
      cat("check passes\n")' "$p" 2>&1
    for s in orig conv; do
      rm -rf "$T/rox-$s-$p"
      cp -r "$T/$s/$p" "$T/rox-$s-$p"
      v=main
      [ "$s" = conv ] && v=v2
      (cd "$T/rox-$s-$p" && R_LIBS=$(lp "$L/toy-$p-$s" "$L/$v") Rscript -e 'roxygen2::roxygenise(load_code = "installed")' > "$T/rox-$s-$p.txt" 2>&1) || true
    done
    echo "--- roxygen, as is against converted: warnings, then differences in NAMESPACE and man/"
    grep -h -E "Warning|✖|Skipping|must" "$T/rox-orig-$p.txt" "$T/rox-conv-$p.txt" || true
    (cd "$T" && diff -ru "rox-orig-$p/NAMESPACE" "rox-conv-$p/NAMESPACE") || true
    (cd "$T" && diff -ru "rox-orig-$p/man" "rox-conv-$p/man") || true
    echo
  done

  echo "### s7toy"
  cp -r "$here/toys/s7toy" "$T/orig/"
  Rscript "$here/codemod.R" "$T/orig/s7toy" "$T/conv/s7toy"
  for s in orig conv; do
    inst "toy-s7toy-$s" "$T/$s/s7toy" && echo "$s: installs"
    echo "$s: make_bar(): $(R_LIBS=$(lp "$L/toy-s7toy-$s") Rscript -e 'x <- s7toy::make_bar(); cat(class(x)[[1]], "with property foo of class", class(x@foo)[[1]])' 2>&1)"
  done
  echo

  for x in "s7noreg NoRegConnection" "s7colon ColonConnection" "s7alias conn_class"; do
    set -- $x
    echo "### $1, installed as is against v2s7, loaded with the S7 candidates"
    inst "toy-$1" "$here/toys/$1" "$L/v2s7" "$L/S7m"
    for v in v2s7 v21s7add; do
      R_LIBS=$(lp "$L/toy-$1" "$L/$v" "$L/S7m") Rscript -e '
        p <- commandArgs(TRUE)[[1]]
        suppressPackageStartupMessages(loadNamespace(p))
        cl <- get(commandArgs(TRUE)[[2]], asNamespace(p))
        cat("DBI", format(packageVersion("DBI")), ";", commandArgs(TRUE)[[2]], "has properties:", names(cl@properties), "\n")
        r <- tryCatch({DBI:::check_backends(); "passes"}, error = function(e) paste("refuses:", sub("\n.*", "", conditionMessage(e))))
        cat("check:", r, "\n")' "$1" "$2" 2>&1
    done
    echo
  done

  # cmtab's .onLoad is written here, as air would replace its tab in a file of the repository
  cp -r "$here/toys/cmtab" "$here/toys/cmassign" "$T/orig/"
  printf '.onLoad <- function(libname,\tpkgname) { options(cmtab.loaded = TRUE); invisible() }\n' > "$T/orig/cmtab/R/aaa.R"
  for p in cmtab cmassign; do
    echo "### $p"
    echo "--- .onLoad as is"
    cat -A "$T/orig/$p/R/aaa.R"
    Rscript "$here/codemod.R" "$T/orig/$p" "$T/conv/$p"
    echo "--- .onLoad, converted"
    cat -A "$T/conv/$p/R/aaa.R"
    inst "toy-$p-conv" "$T/conv/$p" "$L/v2" && echo "converted: installs against v2"
    echo "--- converted, loaded with v21add"
    R_LIBS=$(lp "$L/toy-$p-conv" "$L/v21add") Rscript -e '
      p <- commandArgs(TRUE)[[1]]
      suppressPackageStartupMessages(loadNamespace(p))
      cat(".onLoad ran:", isTRUE(getOption(paste0(p, ".loaded"))), "\n")
      cat("classes defined:", methods::getClasses(asNamespace(p)), "\n")' "$p" 2>&1
    echo
  done
} > "$O/toys.txt" 2>&1
