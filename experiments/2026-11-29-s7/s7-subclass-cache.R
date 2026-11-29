# Question 3: does a subclass defined in another package keep a copy of its S7 parent,
# as an S4 subclass keeps a copy of its S4 superclass?
# base7 defines the abstract S7 class `Base`, as DBI's base classes are abstract, and registers it with S4.
# Version 1.0 has a stored property `a`.
# Version 2.0 adds a stored property `b` with a default and a dynamic property `d` (getter only).
# Three packages subclass `Base`:
# - child7, an S7 subclass `Child`;
# - child4, an S4 subclass `ChildS4` with `contains = S4_contains(base7::Base)`, as documented by S7;
# - child4c, an S4 subclass `ChildS4c` with `contains = "base7::Base"`,
#   as DBI backends write `contains = "DBIConnection"`.
# Each is installed against base7 1.0, then run with base7 2.0, then reinstalled against 2.0.
# Run as: Rscript s7-subclass-cache.R
work <- Sys.getenv(
  "WORK",
  file.path(
    if (nzchar(Sys.getenv("TMPDIR"))) Sys.getenv("TMPDIR") else "/tmp",
    "s7-795"
  )
)
lib <- file.path(work, "lib", "s7-subclass-cache")
unlink(lib, recursive = TRUE)
dir.create(lib, recursive = TRUE)
.libPaths(c(lib, .libPaths()))

make_pkg <- function(name, version, imports, namespace, code) {
  dir <- tempfile(name)
  dir.create(file.path(dir, "R"), recursive = TRUE)
  writeLines(
    c(
      paste0("Package: ", name),
      paste0("Version: ", version),
      "Title: Probe",
      "Description: Probe.",
      "License: CC0",
      "Authors@R: person('A', 'Probe', email = 'probe@example.com', role = c('aut', 'cre'))",
      paste0("Imports: ", imports)
    ),
    file.path(dir, "DESCRIPTION")
  )
  writeLines(namespace, file.path(dir, "NAMESPACE"))
  writeLines(code, file.path(dir, "R", "code.R"))
  out <- suppressWarnings(system2(
    file.path(R.home("bin"), "R"),
    c("CMD", "INSTALL", paste0("--library=", lib), dir),
    stdout = TRUE,
    stderr = TRUE
  ))
  cat(
    "install",
    name,
    version,
    ":",
    grep("DONE|ERROR|^Error|  Can.t|  ", out, value = TRUE),
    sep = " "
  )
  cat("\n")
}

base_ns <- c("import(S7)", "export(Base)", 'exportClasses("base7::Base")')
base <- list(
  "1.0" = c(
    'Base <- new_class("Base", abstract = TRUE, properties = list(a = class_numeric))',
    "S4_register(Base)"
  ),
  "2.0" = c(
    'Base <- new_class("Base", abstract = TRUE, properties = list(',
    "  a = class_numeric,",
    "  b = new_property(class_list, default = quote(list(set = 'by v2'))),",
    "  d = new_property(class_character, getter = function(self) 'computed by v2')",
    "))",
    "S4_register(Base)"
  )
)
children <- function() {
  make_pkg(
    "child7",
    "1.0",
    "S7, base7",
    c("import(S7)", "export(Child)"),
    'Child <- new_class("Child", parent = base7::Base, properties = list(c = class_numeric))'
  )
  make_pkg(
    "child4",
    "1.0",
    "S7, methods, base7",
    c(
      "import(S7)",
      "import(methods)",
      "import(base7)",
      "exportClasses(ChildS4)"
    ),
    'setClass("ChildS4", contains = S4_contains(base7::Base), slots = c(e = "numeric"))'
  )
  make_pkg(
    "child4c",
    "1.0",
    "S7, methods, base7",
    c(
      "import(S7)",
      "import(methods)",
      "import(base7)",
      "exportClasses(ChildS4c)"
    ),
    'setClass("ChildS4c", contains = "base7::Base", slots = c(e = "numeric"))'
  )
}

run <- function(label) {
  code <- '
    t <- function(l, e) {
      r <- tryCatch(paste(format(e), collapse = " "), error = function(e) paste("error:", conditionMessage(e)))
      cat(l, ": ", r, "\n", sep = "")
    }
    t("base7 version", format(packageVersion("base7")))
    t("Base properties in base7", names(base7::Base@properties))
    if (requireNamespace("child7", quietly = TRUE)) {
      x <- child7::Child(a = 1, c = 2)
      t("child7: Child properties", names(child7::Child@properties))
      t("child7: S7_inherits(x, base7::Base)", S7::S7_inherits(x, base7::Base))
      t("child7: x@b", deparse(x@b))
      t("child7: x@d", x@d)
    }
    for (cl in c("ChildS4", "ChildS4c")) {
      pkg <- if (cl == "ChildS4") "child4" else "child4c"
      if (!requireNamespace(pkg, quietly = TRUE)) next
      y <- tryCatch(methods::new(cl, a = 1, e = 3), error = function(e) e)
      if (inherits(y, "error")) {
        t(paste0(pkg, ": new()"), stop(y))
        next
      }
      t(paste0(pkg, ": slot names"), methods::slotNames(cl))
      t(paste0(pkg, ": y@b"), deparse(y@b))
      t(paste0(pkg, ": attr(y, \\"b\\")"), deparse(attr(y, "b")))
      t(paste0(pkg, ": y@d"), deparse(y@d))
    }
  '
  cat("\n##", label, "\n")
  cat(
    system2(
      file.path(R.home("bin"), "Rscript"),
      c("-e", shQuote(code)),
      stdout = TRUE,
      stderr = TRUE,
      env = paste0("R_LIBS=", lib)
    ),
    sep = "\n"
  )
  # S7::prop() on these S4 objects is run in a process of its own with a time limit,
  # because it did not return in an earlier run.
  for (cl in c("ChildS4", "ChildS4c")) {
    for (p in c("a", "b")) {
      code <- sprintf(
        'suppressMessages(loadNamespace("%s")); cat(deparse(S7::prop(methods::new("%s", a = 1), "%s")))',
        if (cl == "ChildS4") "child4" else "child4c",
        cl,
        p
      )
      out <- suppressWarnings(system2(
        "timeout",
        c("5", file.path(R.home("bin"), "Rscript"), "-e", shQuote(code)),
        stdout = TRUE,
        stderr = TRUE,
        env = paste0("R_LIBS=", lib)
      ))
      status <- attr(out, "status")
      res <- if (identical(status, 124L)) {
        "did not return within 5 s"
      } else {
        paste(out, collapse = " ")
      }
      cat(sprintf("%s: S7::prop(new(), \"%s\"): %s\n", cl, p, res))
    }
  }
}

make_pkg("base7", "1.0", "S7", base_ns, base[["1.0"]])
children()
run("subclasses installed against base7 1.0, run with base7 1.0")
make_pkg("base7", "2.0", "S7", base_ns, base[["2.0"]])
run("subclasses installed against base7 1.0, run with base7 2.0")
children()
run("subclasses reinstalled against base7 2.0")
