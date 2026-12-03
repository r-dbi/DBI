# Experiments

Records of measurements, one directory per run, named for the date and the topic.
Each directory holds its method, its scripts, and its recorded output.
The shape follows the experiments page of cynkra/handbook-tools:
<https://github.com/cynkra/handbook-tools/blob/main/handbook/meta/experiments/README.md>.
Nothing here runs on its own or gates a merge, and `R CMD build` ignores the directory.

- [`2026-11-29-s7/`](2026-11-29-s7/README.md): whether DBI's classes and generics can move from S4 to S7
  without breaking installed S4 backends.
  Also whether that would simplify per-object DBI state.
- [`2026-11-29-s7-vendored/`](2026-11-29-s7-vendored/README.md): the same question,
  with a copy of S7 adapted to fix the limitations found there and to offer S7 generics that are also S4 generics.
  Also the cost of S7 dispatch on S4 objects.
  Holds issue drafts for S7.
- [`2026-11-29-s7-s4-dispatch/`](2026-11-29-s7-s4-dispatch/README.md): S7 methods of generics made with `S4_generic()`
  registered with S4 too, for the speed of S4 dispatch and for `getMethod()`, and S7 dispatch in C.
  Also what backend binaries freeze of DBI's classes, refreshing it at load time, and refusing stale backends on purpose.
