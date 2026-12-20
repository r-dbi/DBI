# Experiments

Records of measurements, one directory per run, named for the date and the topic.
Each directory holds its method, its scripts, and its recorded output.
Each record's `README.md` says what it measures, when and on what, and what it supports,
then gives the method, the findings and how to replicate them.
Nothing here runs on its own or gates a merge, and `R CMD build` ignores the directory.

- [`2026-12-20-adbc-drivers-via-dbc/`](2026-12-20-adbc-drivers-via-dbc/README.md): how ADBC drivers install with dbc,
  and how adbi's DBItest suite fares against SQLite, DuckDB, PostgreSQL and MariaDB with those drivers and with the R packages' drivers.
