#!/usr/bin/env bash
# Takes a fresh Ubuntu 24.04 container with R and sudo to every file in output/.
# Installs PostgreSQL and MariaDB, dbc and its drivers, and the R packages, all at pinned versions where they can be pinned.
# Checks adbi with the patches in patches/, smoke-tests each driver,
# and runs adbi's DBItest suite against each backend, with and without the first patch.
# Usage: run-all.sh
# The variables below choose the versions; WORK is the scratch directory, emptied first,
# which also holds the generated database password.
# dbc goes to ~/.local/bin and its drivers to ~/.config/adbc/drivers, where dbc puts them by default.
# Any command that fails stops the script, except in the steps whose failure is the finding, which say so.
# A failing command inside a $(...) that only builds a log line, a heading or a count does not stop it.
# Whether the script finishes or stops, it then checks the whole record for the password,
# and output/ for URIs with credentials and paths of this machine.
set -euo pipefail
shopt -s inherit_errexit

HERE=$(cd "$(dirname "$0")" && pwd)
DBI_CHECKOUT=$(cd "$HERE/../.." && pwd)
ADBI_REPO=${ADBI_REPO:-https://github.com/r-dbi/adbi}
ADBI_REF=${ADBI_REF:-ac5d3294597c453c8cb1c278b9536cd9afb3eae2}
DBC_VERSION=${DBC_VERSION:-0.3.1}
POSTGRESQL_VERSION=${POSTGRESQL_VERSION:-1.13.0}
MYSQL_VERSION=${MYSQL_VERSION:-0.9.0}
SQLITE_VERSION=${SQLITE_VERSION:-1.13.0}
DUCKDB_VERSION=${DUCKDB_VERSION:-2.0.1}
MYSQL_OLD=${MYSQL_OLD:-0.6.1}
MARIADB_VERSION=${MARIADB_VERSION:-0.2.0}
# A dated snapshot of CRAN, with binaries for Ubuntu 24.04 where Posit Package Manager has them
CRAN_SNAPSHOT=${CRAN_SNAPSHOT:-https://packagemanager.posit.co/cran/__linux__/noble/2026-12-18}
WORK=${WORK:-${TMPDIR:-/tmp}/adbc-drivers-via-dbc}
OUT=$HERE/output
DEPS=$WORK/deps
DBC=$HOME/.local/bin/dbc
DRIVERS=$HOME/.config/adbc/drivers

rm -rf "$WORK"
mkdir -p "$WORK/logs" "$WORK/secrets" "$WORK/src" "$WORK/check" "$DEPS" "$OUT/matrix" "$OUT/stderr"
chmod 700 "$WORK/secrets"
rm -f "$OUT"/*.txt "$OUT"/matrix/*.txt "$OUT"/stderr/*.txt

# The checks and the smoke tests run against adbcsqlite unless a step says otherwise.
unset ADBI_TEST_BACKEND ADBI_TEST_POSTGRESQL_URI ADBI_TEST_MYSQL_URI ADBC_DRIVER_PATH

USER_LIB=$(Rscript -e 'cat(path.expand(Sys.getenv("R_LIBS_USER")))')
R_HOME_DIR=$(Rscript -e 'cat(R.home())')
R_TMP_ROOT=$(Rscript -e 'cat(dirname(tempdir()))')
# R sees only the private libraries and its own, not the user's library.
export R_LIBS_USER=$WORK/user-library R_LIBS_SITE=$WORK/site-library

# Runs grep, printing the files it names, and succeeds if it found something or could not read everything,
# that is with grep's status 0 or 2 and above.
grep_finds() {
  local status=0
  grep "$@" >&2 || status=$?
  if [[ $status -ge 2 ]]; then
    echo "grep failed with status $status, so the check is incomplete." >&2
  fi
  [[ $status -ne 1 ]]
}

# Checks output/ for the paths of this machine and for URIs with credentials,
# and the whole record for the password.
leak_check() {
  local password found=0
  password=$(cat "$WORK/secrets/password" 2>/dev/null || true)
  if [[ -n $password ]] && grep_finds -rlF -e "$password" "$HERE"; then
    echo "The record holds the password, or could not be checked for it." >&2
    found=1
  fi
  local roots=() root
  for root in "$HOME/" "$WORK" "$USER_LIB" "$R_HOME_DIR" "$R_TMP_ROOT/Rtmp" "$DBI_CHECKOUT"; do
    if [[ -n $root ]]; then
      roots+=(-e "$root")
    fi
  done
  if grep_finds -rlF "${roots[@]}" "$OUT"; then
    echo "The record holds a path of this machine, or could not be checked for one." >&2
    found=1
  fi
  if grep_finds -rlE '(postgresql|mysql|mariadb)://[^<]*@|@tcp\(' "$OUT"; then
    echo "The record holds a URI with credentials, or could not be checked for one." >&2
    found=1
  fi
  return "$found"
}

on_exit() {
  local status=$?
  set +e
  if ! leak_check; then
    status=1
  fi
  exit "$status"
}
trap on_exit EXIT

# Replaces the password and the paths of this machine by placeholders, matched as fixed strings,
# and strips the load addresses that ldd prints and the trailing spaces that R and dbc print.
redact() {
  REDACT_PASSWORD=$(cat "$WORK/secrets/password" 2>/dev/null || true) REDACT_WORK=$WORK \
    REDACT_USER_LIB=$USER_LIB REDACT_R_HOME=$R_HOME_DIR REDACT_R_TMP=$R_TMP_ROOT \
    REDACT_DBI=$DBI_CHECKOUT REDACT_HOME=$HOME \
    perl -pe '
      BEGIN { $w = quotemeta($ENV{REDACT_WORK}); $t = quotemeta($ENV{REDACT_R_TMP}); }
      s/\Q$ENV{REDACT_PASSWORD}\E/<password>/g if length $ENV{REDACT_PASSWORD};
      s{$w/lib-\w+}{<lib>}g;
      s{$w/adbi-\w+}{<adbi checkout>}g;
      s{$w}{<work>}g;
      s{$t/Rtmp\w*}{<tempdir>}g;
      s/\Q$ENV{REDACT_USER_LIB}\E/<user library>/g;
      s/\Q$ENV{REDACT_R_HOME}\E/<R home>/g;
      s/\Q$ENV{REDACT_DBI}\E/<DBI checkout>/g;
      s/\Q$ENV{REDACT_HOME}\E/~/g;
      s{ \(0x[0-9a-f]+\)$}{};
      s{[ \t]+$}{};
    '
}

log() {
  echo "$*" | redact | tee -a "$OUT/install-log.txt"
}

step() {
  log ""
  log "$1"
}

# Runs a step, a command or a function, in a subshell in which any failing command stops it.
# bash ignores errexit in a function or subshell that runs as part of an || or && list,
# so the step runs with errexit off in this shell and on in the subshell, and its status is kept in STEP_STATUS.
# Its standard output goes to <work>/logs/<name>.stdout,
# and its standard error, redacted, to output/stderr/<name>.txt if there is any.
run_step() {
  local name=$1
  shift
  set +e
  (
    set -e
    "$@"
  ) >"$WORK/logs/$name.stdout" 2>"$WORK/logs/$name.stderr"
  STEP_STATUS=$?
  set -e
  if [[ -s "$WORK/logs/$name.stderr" ]]; then
    redact <"$WORK/logs/$name.stderr" >"$OUT/stderr/$name.txt"
  fi
}

stop_if_failed() {
  if [[ $STEP_STATUS -ne 0 ]]; then
    echo "$1 failed with status $STEP_STATUS, see $2 and $OUT/stderr/$1.txt." >&2
    exit "$STEP_STATUS"
  fi
}

# Runs a step and writes its output, redacted, to the file given first.
# A step that fails stops the script, after its output is written.
record() {
  local out=$1
  shift
  local name=${out#"$OUT"/}
  name=${name%.txt}
  name=${name//\//-}
  run_step "$name" "$@"
  redact <"$WORK/logs/$name.stdout" >"$out"
  stop_if_failed "$name" "$out"
  log "Wrote ${out#"$HERE"/}."
}

# Runs a step whose output stays in <work>/logs; only its standard error goes into the record.
record_stderr() {
  local name=$1
  shift
  run_step "$name" "$@"
  stop_if_failed "$name" "$WORK/logs/$name.stdout"
}

# Runs a command whose failure is the finding, with its standard error in its output,
# and prints its exit status; succeeds only if the command fails.
expect_failure() {
  local status=0
  "$@" 2>&1 || status=$?
  echo "Exit status: $status"
  [[ $status -ne 0 ]]
}

# Prints a command, then runs it, for the outputs that show what dbc did.
show() {
  echo "\$ $*"
  "$@" 2>&1
  echo
}

step "Step 1: the tools that the script uses, and PostgreSQL and MariaDB, from Ubuntu's archive; both servers started."
sudo apt-get update -qq >"$WORK/logs/apt-update.txt" 2>&1
# g++, make and pkg-config are for adbcpostgresql, which the snapshot has only as source.
# Its libpq-dev comes in step 3, after a build without it.
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
  ca-certificates curl git openssl perl binutils g++ make pkg-config \
  postgresql mariadb-server \
  >"$WORK/logs/apt-install.txt" 2>&1
# adbi quotes identifiers with double quotes, which MariaDB reads as strings unless sql_mode has ANSI_QUOTES.
# The other modes are MariaDB's defaults.
printf '[mariadbd]\nsql_mode = %s\n' \
  ANSI_QUOTES,STRICT_TRANS_TABLES,ERROR_FOR_DIVISION_BY_ZERO,NO_AUTO_CREATE_USER,NO_ENGINE_SUBSTITUTION |
  sudo tee /etc/mysql/mariadb.conf.d/99-adbi-ansi-quotes.cnf >/dev/null
sudo service postgresql start >"$WORK/logs/postgresql-start.txt" 2>&1
sudo service mariadb restart >"$WORK/logs/mariadb-start.txt" 2>&1
log "Installed $(dpkg-query -W -f '${Package} ${Version}, ' postgresql mariadb-server | sed 's/, $//')."

step "Step 2: dbc $DBC_VERSION with its official script, then the drivers."
start=$(date +%s)
curl -LsSf https://dbc.columnar.tech/install.sh | sh -s -- --version "$DBC_VERSION" >"$WORK/logs/dbc-install-sh.txt" 2>&1
{
  echo "\$ curl -LsSf https://dbc.columnar.tech/install.sh | sh -s -- --version $DBC_VERSION"
  cat "$WORK/logs/dbc-install-sh.txt"
  echo "(took $(($(date +%s) - start)) s)"
  echo
  show "$DBC" --version
  for driver in "postgresql=$POSTGRESQL_VERSION" "mysql=$MYSQL_VERSION" "sqlite=$SQLITE_VERSION" "duckdb=$DUCKDB_VERSION"; do
    start=$(date +%s)
    show "$DBC" install "$driver"
    echo "(took $(($(date +%s) - start)) s)"
    echo
  done
  show "$DBC" list
  echo "# Files that dbc keeps outside the driver directories, by name only"
  { find "$HOME/.config/columnar" -type f 2>&1 || true; } | sort
  echo
  echo "# An older mysql driver and the mariadb driver, each in a directory of its own,"
  echo "# where adbcdrivermanager looks first if ADBC_DRIVER_PATH names it."
  echo "\$ ADBC_DRIVER_PATH=<work>/drivers-mysql-old dbc install mysql=$MYSQL_OLD"
  ADBC_DRIVER_PATH=$WORK/drivers-mysql-old "$DBC" install "mysql=$MYSQL_OLD" 2>&1
  echo
  echo "\$ ADBC_DRIVER_PATH=<work>/drivers-mariadb dbc install mariadb=$MARIADB_VERSION"
  ADBC_DRIVER_PATH=$WORK/drivers-mariadb "$DBC" install "mariadb=$MARIADB_VERSION" 2>&1
} | sed 's/^\$ [^ ]*\/dbc /$ dbc /' | redact >"$OUT/dbc-install.txt"
log "Installed dbc $("$DBC" --version) and the drivers, see output/dbc-install.txt."

# What the registry offers now, whatever versions the script installs
{
  echo "# Asked on $(date -u +%Y-%m-%d)"
  echo
  for driver in postgresql mysql sqlite duckdb mariadb; do
    show "$DBC" info "$driver"
  done
} | sed 's/^\$ [^ ]*\/dbc /$ dbc /' | redact >"$OUT/dbc-registry.txt"
log "Wrote output/dbc-registry.txt."

{
  for dir in "$DRIVERS" "$WORK/drivers-mysql-old" "$WORK/drivers-mariadb"; do
    echo "## $dir"
    echo
    for manifest in "$dir"/*.toml; do
      echo "### $(basename "$manifest")"
      echo
      cat "$manifest"
      echo
    done
    echo "### Files, with their sizes in bytes"
    echo
    (cd "$dir" && find . -type f -printf '%P %s\n' | sort)
    echo
    echo "### SHA-256 of the shared libraries"
    echo
    (cd "$dir" && sha256sum ./*/*.so | sed 's| \./| |')
    echo
  done
} | redact >"$OUT/driver-files.txt"

POSTGRESQL_SO=$(ls "$DRIVERS"/postgresql_*/libadbc_driver_postgresql.so)
{
  echo "## ldd of the postgresql driver from dbc"
  echo
  ldd "$POSTGRESQL_SO"
  echo
  echo "## Some of libpq's functions, as symbols defined in the driver (t: local, in its text section)"
  echo
  nm "$POSTGRESQL_SO" | grep -E ' (PQconnectdb|PQexec|PQlibVersion)$'
} 2>&1 | redact >"$OUT/postgresql-driver-linking.txt"

step "Step 3: the R packages from the CRAN snapshot, into <work>/deps."
install_packages() {
  Rscript -e '
    args <- commandArgs(TRUE)
    pkgs <- args[-(1:2)]
    install.packages(pkgs, lib = args[[1]], repos = args[[2]], Ncpus = 4L)
    missing <- setdiff(pkgs, rownames(installed.packages(args[[1]])))
    if (length(missing) > 0L) stop("Not installed: ", toString(missing))
  ' "$DEPS" "$CRAN_SNAPSHOT" "$@"
}
record_stderr install-packages install_packages \
  adbcdrivermanager adbcsqlite DBI DBItest nanoarrow arrow bit64 blob withr testthat pkgload devtools \
  lintr roxygen2 commonmark xml2 covr RMariaDB

# adbcpostgresql, which the snapshot has only as source, built once without libpq-dev:
# its failure is the finding, unless libpq-dev was installed before the script ran.
mkdir -p "$WORK/adbcpostgresql-source" "$WORK/lib-nolibpq"
Rscript -e 'download.packages("adbcpostgresql", commandArgs(TRUE)[[1]], repos = commandArgs(TRUE)[[2]])' \
  "$WORK/adbcpostgresql-source" "$CRAN_SNAPSHOT" >"$WORK/logs/download-adbcpostgresql.txt" 2>&1
without_libpq_dev() {
  echo "## R CMD INSTALL $(basename "$WORK"/adbcpostgresql-source/adbcpostgresql_*.tar.gz), without libpq-dev"
  echo
  if dpkg-query -W -f '${Status}\n' libpq-dev 2>/dev/null | grep -q '^install ok installed$'; then
    echo "libpq-dev was installed before the script ran, so the build without it was not measured."
  else
    expect_failure env R_LIBS="$DEPS" R CMD INSTALL -l "$WORK/lib-nolibpq" "$WORK"/adbcpostgresql-source/adbcpostgresql_*.tar.gz
  fi
}
record "$OUT/adbcpostgresql-without-libpq-dev.txt" without_libpq_dev
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq libpq-dev >"$WORK/logs/apt-install-libpq-dev.txt" 2>&1
record_stderr install-adbcpostgresql install_packages adbcpostgresql

{
  echo "Repository: $CRAN_SNAPSHOT"
  echo "Installed as binaries: $(cat "$WORK"/logs/install-packages.std* "$WORK"/logs/install-adbcpostgresql.std* |
    grep -c '^\* installing \*binary\* package') packages"
  echo "Installed from source: $(cat "$WORK"/logs/install-packages.std* "$WORK"/logs/install-adbcpostgresql.std* |
    sed -n 's/^\* installing \*source\* package .\(.*\). \.\.\.$/\1/p' | sort | paste -sd ' ' -)"
} | redact >"$OUT/r-packages.txt"
{
  echo
  echo "## ldd of adbcpostgresql's shared library, for comparison"
  echo
  ldd "$DEPS/adbcpostgresql/libs/adbcpostgresql.so"
} 2>&1 | redact >>"$OUT/postgresql-driver-linking.txt"
log "Installed $(dpkg-query -W -f '${Package} ${Version}' libpq-dev) and the R packages, see output/r-packages.txt."

step "Step 4: a role on each server, with a password generated now and kept in <work>/secrets."
openssl rand -hex 16 >"$WORK/secrets/password"
PASSWORD=$(cat "$WORK/secrets/password")
sudo -u postgres psql -q -v ON_ERROR_STOP=1 >"$WORK/logs/role-postgresql.txt" 2>&1 <<EOF
SELECT 'CREATE ROLE adbi LOGIN CREATEDB' WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'adbi')\gexec
ALTER ROLE adbi PASSWORD '$PASSWORD';
EOF
sudo mariadb >"$WORK/logs/role-mariadb.txt" 2>&1 <<EOF
CREATE USER IF NOT EXISTS 'adbi'@'localhost';
ALTER USER 'adbi'@'localhost' IDENTIFIED BY '$PASSWORD';
GRANT ALL PRIVILEGES ON \`adbi%\`.* TO 'adbi'@'localhost';
EOF
log "Created the role adbi on PostgreSQL and the user adbi on MariaDB."

# An empty database of this name on both servers
fresh_db() {
  sudo -u postgres psql -q -v ON_ERROR_STOP=1 -c "DROP DATABASE IF EXISTS $1" -c "CREATE DATABASE $1 OWNER adbi" \
    >>"$WORK/logs/databases.txt" 2>&1
  sudo mariadb -e "DROP DATABASE IF EXISTS $1; CREATE DATABASE $1" >>"$WORK/logs/databases.txt" 2>&1
}

step "Step 5: adbi at $(echo "$ADBI_REF" | cut -c1-7) with patches, each in a checkout and a private library."
git clone -q "$ADBI_REPO" "$WORK/adbi-src"

# A checkout of adbi at ADBI_REF with the given patches applied by git am,
# installed into a private library with the commit as RemoteSha.
# Committing with a fixed name and the author's date gives the same commits on every run.
adbi_checkout() {
  local name=$1
  shift
  local dir=$WORK/adbi-$name
  git clone -q "$WORK/adbi-src" "$dir"
  git -C "$dir" checkout -q -B experiment "$ADBI_REF"
  if [[ $# -gt 0 ]]; then
    git -C "$dir" -c user.name="adbc experiment" -c user.email="experiment@example.invalid" \
      am -q --committer-date-is-author-date "$@"
  fi
  local sha
  sha=$(git -C "$dir" rev-parse HEAD)
  mkdir -p "$WORK/src/adbi-$name" "$WORK/lib-$name"
  git -C "$dir" archive HEAD | tar -x -C "$WORK/src/adbi-$name"
  echo "RemoteSha: $sha" >>"$WORK/src/adbi-$name/DESCRIPTION"
  record_stderr "install-adbi-$name" env R_LIBS="$DEPS" R CMD INSTALL --no-docs -l "$WORK/lib-$name" "$WORK/src/adbi-$name"
  log "adbi-$name: $(git -C "$dir" log --first-parent --reverse --format='%h %s' "$ADBI_REF^..HEAD" | paste -sd ';' | sed 's/;/; /g')."
}

PATCH_1=$(ls "$HERE"/patches/0001-*.patch)
PATCH_2=$(ls "$HERE"/patches/0002-*.patch)
adbi_checkout 1 "$PATCH_1"
adbi_checkout a "$PATCH_2"
adbi_checkout b "$PATCH_1" "$PATCH_2"

step "Step 6: adbi's tests and linters with the first patch, then with both, and R CMD check with both."
for name in 1 b; do
  record "$OUT/adbi-checks-$name.txt" env R_LIBS="$WORK/lib-$name:$DEPS" Rscript "$HERE/adbi-checks.R" "$WORK/adbi-$name"
done

# The test that the first patch adds, without the fix that it tests: its failure is the finding.
git clone -q "$WORK/adbi-1" "$WORK/adbi-nofix"
git -C "$WORK/adbi-nofix" checkout -q "$ADBI_REF" -- R/utils.R
without_fix() (
  echo "## adbi-1 with R/utils.R as in $(echo "$ADBI_REF" | cut -c1-7), test-utils.R"
  echo
  cd "$WORK/adbi-nofix"
  expect_failure env R_LIBS="$WORK/lib-1:$DEPS" Rscript -e '
    pkgload::load_all(quiet = TRUE)
    testthat::test_file("tests/testthat/test-utils.R", reporter = "summary", stop_on_failure = TRUE)
  '
)
record "$OUT/adbi-checks-1-without-fix.txt" without_fix

# A backend that ADBI_TEST_BACKEND names but that cannot be used: each failure is the finding.
backend_errors() {
  local backend
  for backend in adbcpostgresql postgresql mysql unknown; do
    echo "## ADBI_TEST_BACKEND=$backend, with no URI set"
    echo
    expect_failure env ADBI_TEST_BACKEND="$backend" NOT_CRAN=true R_LIBS="$WORK/lib-b:$DEPS" \
      Rscript -e 'testthat::test_local(commandArgs(TRUE)[[1]], filter = "DBItest", reporter = "summary")' "$WORK/adbi-b"
    echo
  done
  echo "## ADBI_TEST_BACKEND=sqlite, with XDG_CONFIG_HOME naming an empty directory, so that no driver is installed"
  echo
  mkdir -p "$WORK/empty-config"
  expect_failure env ADBI_TEST_BACKEND=sqlite XDG_CONFIG_HOME="$WORK/empty-config" NOT_CRAN=true R_LIBS="$WORK/lib-b:$DEPS" \
    Rscript -e 'testthat::test_local(commandArgs(TRUE)[[1]], filter = "DBItest", reporter = "summary")' "$WORK/adbi-b"
}
record "$OUT/adbi-checks-backend-errors.txt" backend_errors

build_b() (
  cd "$WORK/check"
  R_LIBS=$DEPS R CMD build "$WORK/adbi-b"
)
record_stderr build-adbi-b build_b
check_b() (
  cd "$WORK/check"
  R_LIBS=$DEPS R CMD check --no-manual adbi_*.tar.gz
)
record "$OUT/r-cmd-check-b.txt" check_b
log "R CMD check: $(grep '^Status:' "$OUT/r-cmd-check-b.txt")."

step "Step 7: versions."
versions() {
  echo "## System"
  echo
  . /etc/os-release
  echo "$PRETTY_NAME, $(uname -m)"
  dpkg-query -W -f '${Package} ${Version}\n' postgresql postgresql-16 mariadb-server libpq-dev
  echo
  echo "## Servers"
  echo
  sudo -u postgres psql -Atc 'SELECT version()'
  sudo mariadb -Ne 'SELECT VERSION(), @@GLOBAL.sql_mode'
  echo
  echo "## dbc"
  echo
  "$DBC" --version
  echo
  echo "## R and R packages, with the library of adbi-b first"
  echo
  R_LIBS="$WORK/lib-b:$DEPS" Rscript "$HERE/versions.R"
}
record "$OUT/versions.txt" versions

step "Step 8: smoke tests through the Driver Manager names, with adbi-a and adbi-b."
for name in a b; do
  fresh_db adbi_smoke
  record "$OUT/smoke-$name.txt" env \
    ADBI_TEST_POSTGRESQL_URI="postgresql://adbi:$PASSWORD@localhost:5432/adbi_smoke" \
    ADBI_TEST_MYSQL_URI="mysql://adbi:$PASSWORD@localhost:3306/adbi_smoke" \
    SMOKE_MARIADB_URI="mariadb://adbi:$PASSWORD@localhost:3306/adbi_smoke" \
    SMOKE_MYSQL_OLD_MANIFEST="$WORK/drivers-mysql-old/mysql.toml" \
    SMOKE_MARIADB_MANIFEST="$WORK/drivers-mariadb/mariadb.toml" \
    R_LIBS="$WORK/lib-$name:$DEPS" Rscript "$HERE/smoke.R"
done
fresh_db adbi_numeric
record "$OUT/numeric-postgresql.txt" env \
  ADBI_TEST_POSTGRESQL_URI="postgresql://adbi:$PASSWORD@localhost:5432/adbi_numeric" \
  R_LIBS="$WORK/lib-b:$DEPS" Rscript "$HERE/numeric.R"

step "Step 9: adbi's DBItest suite against each backend, one after the other, each in an empty database."
# Failing specs, such as all of mysql 0.9.0 against MariaDB, are the findings:
# dbitest.R records them and exits with status 0, and fails only if the suite cannot run.
for name in a b; do
  for backend in adbcsqlite sqlite duckdb adbcpostgresql postgresql mysql mysql-old; do
    db=adbi_${name}_${backend//-/_}
    fresh_db "$db"
    driver_path=()
    if [[ $backend == mysql-old ]]; then
      driver_path=(ADBC_DRIVER_PATH="$WORK/drivers-mysql-old")
    fi
    record "$OUT/matrix/$name-$backend.txt" env "${driver_path[@]}" \
      ADBI_TEST_BACKEND="${backend%-old}" \
      ADBI_TEST_POSTGRESQL_URI="postgresql://adbi:$PASSWORD@localhost:5432/$db" \
      ADBI_TEST_MYSQL_URI="mysql://adbi:$PASSWORD@localhost:3306/$db" \
      NOT_CRAN=true R_LIBS="$WORK/lib-$name:$DEPS" \
      Rscript "$HERE/dbitest.R" "$WORK/adbi-$name" "$name-$backend"
    log "  $(sed -n 's/^\(Failed\|Errors\): //p' "$OUT/matrix/$name-$backend.txt" | paste -sd / -) failed/errors."
  done
done

step "Step 10: the summary."
record "$OUT/summary.txt" env R_LIBS="$DEPS" Rscript "$HERE/summary.R" "$OUT/matrix"

log ""
log "Done."
