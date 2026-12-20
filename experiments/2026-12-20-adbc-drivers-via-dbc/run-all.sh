#!/bin/sh
# Takes a fresh Ubuntu container with R and sudo to every file in output/:
# installs PostgreSQL and MariaDB, dbc and its drivers, and the R packages,
# checks adbi with the patches in patches/, smoke-tests each driver,
# and runs adbi's DBItest suite against each backend, with and without the first patch.
# Usage: run-all.sh
# ADBI_REPO and ADBI_REF name adbi's repository and base commit, MYSQL_OLD an older mysql driver,
# and WORK the scratch directory, emptied first, which also holds the generated database password.
# dbc goes to ~/.local/bin and its drivers to ~/.config/adbc/drivers, as dbc puts them by default.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
ADBI_REPO=${ADBI_REPO:-https://github.com/r-dbi/adbi}
ADBI_REF=${ADBI_REF:-ac5d3294597c453c8cb1c278b9536cd9afb3eae2}
MYSQL_OLD=${MYSQL_OLD:-0.6.1}
WORK=${WORK:-${TMPDIR:-/tmp}/adbc-drivers-via-dbc}
OUT=$HERE/output
DBC=$HOME/.local/bin/dbc
DRIVERS=$HOME/.config/adbc/drivers

rm -rf "$WORK"
mkdir -p "$WORK/logs" "$WORK/secrets" "$WORK/src" "$WORK/check" "$OUT/matrix"
chmod 700 "$WORK/secrets"
rm -f "$OUT"/*.txt "$OUT"/matrix/*.txt

# The checks and the smoke tests run against adbcsqlite unless a step says otherwise.
unset ADBI_TEST_BACKEND ADBI_TEST_POSTGRESQL_URI ADBI_TEST_MYSQL_URI ADBC_DRIVER_PATH || true

R_USER_LIB=$(Rscript -e 'cat(path.expand(Sys.getenv("R_LIBS_USER")))')
R_HOME_DIR=$(Rscript -e 'cat(R.home())')

# Replaces the password and the paths of this machine by placeholders, matched as fixed strings,
# strips the load addresses that ldd prints, and the trailing spaces that R and dbc print.
redact() {
  REDACT_PASSWORD=$(cat "$WORK/secrets/password" 2>/dev/null || true) REDACT_WORK=$WORK \
    REDACT_USER_LIB=$R_USER_LIB REDACT_R_HOME=$R_HOME_DIR REDACT_HOME=$HOME \
    perl -pe '
      BEGIN { $w = quotemeta($ENV{REDACT_WORK}); }
      s/\Q$ENV{REDACT_PASSWORD}\E/<password>/g if length $ENV{REDACT_PASSWORD};
      s{$w/lib-\w+}{<lib>}g;
      s{$w/adbi-\w+}{<adbi checkout>}g;
      s{$w}{<work>}g;
      s/\Q$ENV{REDACT_USER_LIB}\E/<user library>/g;
      s/\Q$ENV{REDACT_R_HOME}\E/<R home>/g;
      s/\Q$ENV{REDACT_HOME}\E/~/g;
      s{/tmp/Rtmp[A-Za-z0-9]*}{<tempdir>}g;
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

# Prints a command, then runs it, for the outputs that show what dbc did.
show() {
  echo "\$ $*"
  "$@" 2>&1
  echo
}

step "Step 1: PostgreSQL, MariaDB and libpq-dev from Ubuntu's archive, and both servers started."
sudo apt-get update -qq >"$WORK/logs/apt-update.txt" 2>&1
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq postgresql mariadb-server libpq-dev \
  >"$WORK/logs/apt-install.txt" 2>&1
# adbi quotes identifiers with double quotes, which MariaDB reads as strings unless sql_mode has ANSI_QUOTES.
# The other modes are MariaDB's defaults.
printf '[mariadbd]\nsql_mode = %s\n' \
  ANSI_QUOTES,STRICT_TRANS_TABLES,ERROR_FOR_DIVISION_BY_ZERO,NO_AUTO_CREATE_USER,NO_ENGINE_SUBSTITUTION |
  sudo tee /etc/mysql/mariadb.conf.d/99-adbi-ansi-quotes.cnf >/dev/null
sudo service postgresql start >"$WORK/logs/postgresql-start.txt" 2>&1
sudo service mariadb restart >"$WORK/logs/mariadb-start.txt" 2>&1
log "Installed $(dpkg-query -W -f '${Package} ${Version}, ' postgresql mariadb-server libpq-dev | sed 's/, $//')."

step "Step 2: dbc with its official script, then the drivers."
start=$(date +%s)
curl -LsSf https://dbc.columnar.tech/install.sh | sh >"$WORK/logs/dbc-install-sh.txt" 2>&1
{
  echo '$ curl -LsSf https://dbc.columnar.tech/install.sh | sh'
  cat "$WORK/logs/dbc-install-sh.txt"
  echo "(took $(($(date +%s) - start)) s)"
  echo
  show "$DBC" --version
  for driver in postgresql mysql sqlite duckdb; do
    start=$(date +%s)
    show "$DBC" install "$driver"
    echo "(took $(($(date +%s) - start)) s)"
    echo
  done
  show "$DBC" list
  echo "# Files that dbc keeps outside the driver directories, by name only"
  find "$HOME/.config/columnar" -type f 2>&1 | sort
  echo
  echo "# An older mysql driver and the mariadb driver, each in a directory of its own,"
  echo "# where adbcdrivermanager looks first if ADBC_DRIVER_PATH names it."
  echo "\$ ADBC_DRIVER_PATH=<work>/drivers-mysql-old dbc install mysql=$MYSQL_OLD"
  ADBC_DRIVER_PATH=$WORK/drivers-mysql-old "$DBC" install "mysql=$MYSQL_OLD" 2>&1
  echo
  echo "\$ ADBC_DRIVER_PATH=<work>/drivers-mariadb dbc install mariadb"
  ADBC_DRIVER_PATH=$WORK/drivers-mariadb "$DBC" install mariadb 2>&1
} | sed 's/^\$ [^ ]*\/dbc /$ dbc /' | redact >"$OUT/dbc-install.txt"
log "Installed $("$DBC" --version) and the drivers, see output/dbc-install.txt."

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

step "Step 3: the R packages, as binaries where the repository has them."
Rscript -e '
  pkgs <- c(
    "adbcdrivermanager", "adbcsqlite", "adbcpostgresql", "DBItest", "arrow", "bit64", "blob",
    "withr", "testthat", "devtools", "lintr", "covr", "nanoarrow"
  )
  install.packages(setdiff(pkgs, rownames(installed.packages())))
' >"$WORK/logs/install-packages.txt" 2>&1
{
  echo
  echo "## ldd of adbcpostgresql's shared library, for comparison"
  echo
  ldd "$(Rscript -e 'cat(system.file("libs", "adbcpostgresql.so", package = "adbcpostgresql"))')"
} 2>&1 | redact >>"$OUT/postgresql-driver-linking.txt"
log "Installed the missing R packages."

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
  name=$1
  shift
  dir=$WORK/adbi-$name
  git clone -q "$WORK/adbi-src" "$dir"
  git -C "$dir" checkout -q -B experiment "$ADBI_REF"
  if [ $# -gt 0 ]; then
    git -C "$dir" -c user.name="adbc experiment" -c user.email="experiment@example.invalid" \
      am -q --committer-date-is-author-date "$@"
  fi
  sha=$(git -C "$dir" rev-parse HEAD)
  mkdir -p "$WORK/src/adbi-$name" "$WORK/lib-$name"
  git -C "$dir" archive HEAD | tar -x -C "$WORK/src/adbi-$name"
  echo "RemoteSha: $sha" >>"$WORK/src/adbi-$name/DESCRIPTION"
  R CMD INSTALL --no-docs -l "$WORK/lib-$name" "$WORK/src/adbi-$name" >"$WORK/logs/install-adbi-$name.txt" 2>&1
  log "adbi-$name: $(git -C "$dir" log --first-parent --reverse --format='%h %s' "$ADBI_REF^..HEAD" | paste -sd ';' | sed 's/;/; /g')."
}

PATCH_1=$(ls "$HERE"/patches/0001-*.patch)
PATCH_2=$(ls "$HERE"/patches/0002-*.patch)
adbi_checkout 1 "$PATCH_1"
adbi_checkout a "$PATCH_2"
adbi_checkout b "$PATCH_1" "$PATCH_2"

step "Step 6: adbi's tests and linters with the first patch, then with both, and R CMD check with both."
for name in 1 b; do
  R_LIBS=$WORK/lib-$name Rscript "$HERE/adbi-checks.R" "$WORK/adbi-$name" 2>&1 | redact >"$OUT/adbi-checks-$name.txt"
  log "Wrote output/adbi-checks-$name.txt."
done
# The test that the first patch adds, run without the fix it tests
git clone -q "$WORK/adbi-1" "$WORK/adbi-nofix"
git -C "$WORK/adbi-nofix" checkout -q "$ADBI_REF" -- R/utils.R
{
  echo "## adbi-1 with R/utils.R as in $(echo "$ADBI_REF" | cut -c1-7), test-utils.R"
  echo
  (cd "$WORK/adbi-nofix" && R_LIBS=$WORK/lib-1 Rscript -e '
    pkgload::load_all(quiet = TRUE)
    testthat::test_file("tests/testthat/test-utils.R", reporter = "summary")
  ') 2>&1 || true
} | redact >"$OUT/adbi-checks-1-without-fix.txt"
log "Wrote output/adbi-checks-1-without-fix.txt."
{
  for backend in adbcpostgresql postgresql mysql unknown; do
    echo "## ADBI_TEST_BACKEND=$backend, with no URI set"
    echo
    ADBI_TEST_BACKEND=$backend NOT_CRAN=true R_LIBS=$WORK/lib-b \
      Rscript -e 'testthat::test_local(commandArgs(TRUE)[[1]], filter = "DBItest", reporter = "summary")' \
      "$WORK/adbi-b" 2>&1 || true
    echo
  done
} | redact >"$OUT/adbi-checks-backend-unavailable.txt"
log "Wrote output/adbi-checks-backend-unavailable.txt."
(
  cd "$WORK/check"
  R CMD build "$WORK/adbi-b" >"$WORK/logs/build-adbi-b.txt" 2>&1
  R CMD check --no-manual adbi_*.tar.gz >"$WORK/logs/check-adbi-b.txt" 2>&1 || true
)
redact <"$WORK/logs/check-adbi-b.txt" >"$OUT/r-cmd-check-b.txt"
log "Wrote output/r-cmd-check-b.txt: $(grep '^Status:' "$OUT/r-cmd-check-b.txt")."

step "Step 7: versions."
{
  echo "## System"
  echo
  . /etc/os-release && echo "$PRETTY_NAME, $(uname -m)"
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
  R_LIBS=$WORK/lib-b Rscript "$HERE/versions.R"
} 2>&1 | redact >"$OUT/versions.txt"
log "Wrote output/versions.txt."

step "Step 8: smoke tests through the Driver Manager names, with adbi-a and adbi-b."
for name in a b; do
  fresh_db adbi_smoke
  ADBI_TEST_POSTGRESQL_URI="postgresql://adbi:$PASSWORD@localhost:5432/adbi_smoke" \
    ADBI_TEST_MYSQL_URI="mysql://adbi:$PASSWORD@localhost:3306/adbi_smoke" \
    SMOKE_MARIADB_URI="mariadb://adbi:$PASSWORD@localhost:3306/adbi_smoke" \
    SMOKE_MYSQL_OLD_MANIFEST=$WORK/drivers-mysql-old/mysql.toml \
    SMOKE_MARIADB_MANIFEST=$WORK/drivers-mariadb/mariadb.toml \
    R_LIBS=$WORK/lib-$name Rscript "$HERE/smoke.R" 2>&1 | redact >"$OUT/smoke-$name.txt"
  log "Wrote output/smoke-$name.txt."
done
fresh_db adbi_numeric
ADBI_TEST_POSTGRESQL_URI="postgresql://adbi:$PASSWORD@localhost:5432/adbi_numeric" \
  R_LIBS=$WORK/lib-b Rscript "$HERE/numeric.R" 2>&1 | redact >"$OUT/numeric-postgresql.txt"
log "Wrote output/numeric-postgresql.txt."

step "Step 9: adbi's DBItest suite against each backend, one after the other, each in an empty database."
for name in a b; do
  for backend in adbcsqlite sqlite duckdb adbcpostgresql postgresql mysql mysql-old; do
    db=adbi_${name}_$(echo "$backend" | tr - _)
    fresh_db "$db"
    if [ "$backend" = mysql-old ]; then
      driver_path=$WORK/drivers-mysql-old
    else
      driver_path=
    fi
    env ADBI_TEST_BACKEND="${backend%-old}" \
      ADBI_TEST_POSTGRESQL_URI="postgresql://adbi:$PASSWORD@localhost:5432/$db" \
      ADBI_TEST_MYSQL_URI="mysql://adbi:$PASSWORD@localhost:3306/$db" \
      ${driver_path:+ADBC_DRIVER_PATH=$driver_path} \
      NOT_CRAN=true R_LIBS=$WORK/lib-$name \
      Rscript "$HERE/dbitest.R" "$WORK/adbi-$name" "$name-$backend" \
      2>"$WORK/logs/matrix-$name-$backend.txt" | redact >"$OUT/matrix/$name-$backend.txt"
    log "Wrote output/matrix/$name-$backend.txt: $(sed -n 's/^\(Failed\|Errors\): //p' "$OUT/matrix/$name-$backend.txt" |
      paste -sd / -) failed/errors."
  done
done

step "Step 10: the summary."
Rscript "$HERE/summary.R" "$OUT/matrix" | redact >"$OUT/summary.txt"
log "Wrote output/summary.txt."

# Nothing in the record may hold the password, a URI with credentials, or a path of this machine.
if grep -rqF -e "$PASSWORD" -e "$HOME/" -e "$WORK" "$HERE"; then
  echo "The record holds the password or a path of this machine:" >&2
  grep -rlF -e "$PASSWORD" -e "$HOME/" -e "$WORK" "$HERE" >&2
  exit 1
fi
if grep -rqE '(postgresql|mysql|mariadb)://[^<]*@|@tcp\(' "$OUT"; then
  echo "The record holds a URI with credentials." >&2
  exit 1
fi
log ""
log "Done."
