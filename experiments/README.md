# Experiments

Records of measurements, one directory per run, named for the date and the topic.
Each directory holds its method, its scripts, and its recorded output.
The shape follows the experiments page of cynkra/handbook-tools:
<https://github.com/cynkra/handbook-tools/blob/main/handbook/meta/experiments/README.md>.
Nothing here runs on its own or gates a merge, and `R CMD build` ignores the directory.

- [`2026-11-29-s7/`](2026-11-29-s7/README.md): whether DBI's classes and generics can move from S4 to S7
  without breaking installed S4 backends.
  Also whether that would simplify per-object DBI state.
