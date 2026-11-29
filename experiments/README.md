# Experiments

Records of measurements, one directory per run, named for the date and the topic.
Each directory holds its method, its scripts, and its recorded output.
The shape follows the experiments page of cynkra/handbook-tools:
<https://github.com/cynkra/handbook-tools/blob/main/handbook/meta/experiments/README.md>.
Nothing here runs on its own or gates a merge, and `R CMD build` ignores the directory.

- [`2026-11-29-dbi-slot-old-backend/`](2026-11-29-dbi-slot-old-backend/README.md): what works and what fails with the `.dbi` slot
  of [#794](https://github.com/r-dbi/DBI/pull/794) for backends installed against a DBI without it, and the reverse.
