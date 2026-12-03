# Codemod: moves a package's top-level class and method definitions into a function that .onLoad calls,
# so that the installed package freezes no class definitions and they follow the DBI loaded at run time.
# Usage: Rscript codemod.R <source package> <output directory>
# Writes the converted copy to <output directory> and one line of tab-separated results to stdout:
# package, files, moved expressions, moved with a roxygen block, flags.
# The source is only read and parsed, never evaluated.
#
# What it moves, in collation order, from each top-level expression that calls one of `defining`
# outside a function literal, also inside if(), local() or {}:
# - an assignment `X <- <expr>` becomes `assign("X", <expr>, envir = where)`,
#   and `X <- NULL` stays at top level, so that the binding exists and code that refers to it passes R CMD check;
# - any other expression moves as it is, with `env = where` added to S4_register().
# Top-level expressions that query classes or methods (`querying`) move too, as they need the classes,
# and are flagged for review.
# So do top-level expressions that refer to an object assigned by a moved expression, such as new_union() or new_property()
# of a moved S7 class, as they would otherwise see the NULL placeholder; they are flagged too.
# Roxygen sees only top-level blocks, so a moved expression's block stays at top level, on NULL,
# with the tags roxygen would have derived from the call: @name, @exportClass, @exportMethod, @export <name>,
# @usage for methods and generics, and @docType class.
# @describeIn becomes @rdname, which loses its description, and is flagged.
# A block on another assignment stays on the placeholder `X <- NULL`, and is flagged.
# .onLoad, existing or added, first calls .dbi_define(), which uses DBI::dbiDefineBackend() where DBI has it,
# and does nothing once the namespace is sealed.
# An .onLoad assigned with <-, = or <<- to a function literal, also written \(), is patched, its body wrapped in braces if needed.
# An .onLoad assigned anything else is flagged and left to a hand edit; no second .onLoad is added then.

defining <- c(
  "setClass",
  "setClassUnion",
  "setRefClass",
  "setValidity",
  "setOldClass",
  "setGeneric",
  "setMethod",
  "setReplaceMethod",
  "setAs",
  "new_class",
  "S4_register",
  "method<-"
)
querying <- c(
  "getMethod",
  "selectMethod",
  "existsMethod",
  "hasMethod",
  "getClass",
  "getClassDef",
  "new",
  "validObject",
  "slotNames",
  "showMethods",
  "isVirtualClass",
  "removeMethod",
  "getGenerics"
)

args <- commandArgs(TRUE)
src <- normalizePath(args[[1]])
out <- args[[2]]
pkg <- basename(src)

unlink(out, recursive = TRUE)
dir.create(dirname(out), recursive = TRUE, showWarnings = FALSE)
tmp <- tempfile(tmpdir = dirname(out))
dir.create(tmp)
stopifnot(file.copy(src, tmp, recursive = TRUE))
stopifnot(file.rename(file.path(tmp, pkg), out))
unlink(tmp, recursive = TRUE)
unlink(file.path(out, "MD5"))
flags <- character()
flag <- function(...) flags <<- c(flags, paste0(...))

# Collation order
desc <- read.dcf(file.path(out, "DESCRIPTION"))
pkg <- unname(desc[1, "Package"])
files <- list.files(file.path(out, "R"), pattern = "\\.[RrSsq]$")
if ("Collate" %in% colnames(desc)) {
  collate <- scan(text = desc[1, "Collate"], what = "", quiet = TRUE)
  files <- collate[collate %in% files]
} else {
  files <- files[order(files, method = "radix")]
}
if (length(list.dirs(file.path(out, "R"), recursive = FALSE)) > 0) {
  flag("platform R/ subdirectories not converted")
}

fn_name <- function(x) {
  if (is.name(x)) {
    return(as.character(x))
  }
  if (
    is.call(x) &&
      (identical(x[[1]], as.name("::")) || identical(x[[1]], as.name(":::")))
  ) {
    return(as.character(x[[3]]))
  }
  NA_character_
}

# Names of the calls in an expression, outside function literals
calls_outside_functions <- function(e) {
  if (!is.call(e)) {
    return(character())
  }
  head <- e[[1]]
  if (identical(head, as.name("function"))) {
    return(character())
  }
  name <- fn_name(head)
  res <- if (is.na(name)) character() else name
  # `method(g, X) <- f`
  if (
    name %in%
      c("<-", "=", "<<-") &&
      is.call(e[[2]]) &&
      identical(fn_name(e[[2]][[1]]), "method")
  ) {
    res <- c(res, "method<-")
  }
  for (k in seq_along(e)[-1]) {
    x <- e[[k]]
    if (!missing(x) && is.call(x)) {
      res <- c(res, calls_outside_functions(x))
    }
  }
  res
}
# Names of the calls inside function literals
calls_inside_functions <- function(e, inside = FALSE) {
  if (!is.call(e)) {
    return(character())
  }
  head <- e[[1]]
  if (identical(head, as.name("function"))) {
    inside <- TRUE
  }
  name <- fn_name(head)
  res <- if (inside && !is.na(name)) name else character()
  for (k in seq_along(e)[-1]) {
    x <- e[[k]]
    if (!missing(x) && is.call(x)) {
      res <- c(res, calls_inside_functions(x, inside))
    }
  }
  res
}

# Symbols an expression refers to, outside function literals
names_outside_functions <- function(e) {
  if (is.name(e)) {
    return(as.character(e))
  }
  if (!is.call(e) || identical(e[[1]], as.name("function"))) {
    return(character())
  }
  res <- character()
  for (k in seq_along(e)) {
    x <- e[[k]]
    if (!missing(x)) {
      res <- c(res, names_outside_functions(x))
    }
  }
  res
}

# Top-level function definitions, for the formals of methods given by name
top_functions <- list()
generic_signatures <- list()
generic_defs <- list()
parsed <- list()
for (f in files) {
  path <- file.path(out, "R", f)
  lines <- readLines(path, warn = FALSE)
  exprs <- tryCatch(parse(path, keep.source = TRUE), error = function(e) e)
  if (inherits(exprs, "error")) {
    flag("parse error in ", f)
    next
  }
  parsed[[f]] <- list(lines = lines, exprs = exprs)
  for (e in exprs) {
    if (
      is.call(e) &&
        fn_name(e[[1]]) %in% c("<-", "=") &&
        is.name(e[[2]]) &&
        is.call(e[[3]]) &&
        identical(e[[3]][[1]], as.name("function"))
    ) {
      top_functions[[as.character(e[[2]])]] <- e[[3]][[2]]
    }
  }
}

# Usage as roxygen writes it: on one line if the call with the bare name fits into 80 columns,
# otherwise one argument per line. Backslashes and percent signs are escaped for Rd.
usage_lines <- function(head, fmls, name = head, tail = "") {
  parts <- gsub("\\", "\\\\", formals_parts(fmls), fixed = TRUE)
  parts <- gsub("%", "\\%", parts, fixed = TRUE)
  one <- paste0(head, "(", paste(parts, collapse = ", "), ")", tail)
  if (
    nchar(paste0(name, "(", paste(parts, collapse = ", "), ")")) <= 80 ||
      length(parts) == 0
  ) {
    return(paste0("#' @usage ", one))
  }
  c(
    paste0("#' @usage ", head, "("),
    paste0("#'   ", parts, c(rep(",", length(parts) - 1), "")),
    paste0("#' )", tail)
  )
}

# The formals of a generic: from a setGeneric() in the package's sources, from DBI, or from the methods package
generic_formals <- function(g) {
  for (e in generic_defs) {
    if (identical(e$name, g)) {
      return(e$formals)
    }
  }
  gen <- NULL
  if (requireNamespace("DBI", quietly = TRUE)) {
    gen <- tryCatch(
      methods::getGeneric(g, where = asNamespace("DBI")),
      error = function(e) NULL
    )
  }
  if (is.null(gen)) {
    gen <- tryCatch(methods::getGeneric(g), error = function(e) NULL)
  }
  if (is.null(gen)) NULL else as.list(formals(gen))
}

# The formals that a method's usage shows, as roxygen writes them after methods has handled the method:
# the method's own, with the generic's defaults for arguments that have none where both have the same arguments
method_formals <- function(g, fmls) {
  gen <- generic_formals(g)
  if (is.null(gen) || is.null(fmls)) {
    return(fmls)
  }
  fmls <- as.list(fmls)
  if (!identical(names(fmls), names(gen))) {
    # methods wraps the method in .local, and roxygen shows the method's own formals
    return(fmls)
  }
  for (n in names(fmls)) {
    if (
      identical(fmls[[n]], quote(expr = )) &&
        !identical(gen[[n]], quote(expr = ))
    ) {
      fmls[n] <- gen[n]
    }
  }
  fmls
}
formals_parts <- function(fmls) {
  if (is.null(fmls)) {
    return(character())
  }
  vapply(
    names(fmls),
    function(n) {
      if (identical(fmls[[n]], quote(expr = ))) {
        n
      } else {
        paste0(n, " = ", paste(deparse(fmls[[n]]), collapse = " "))
      }
    },
    ""
  )
}
literal_strings <- function(e) {
  if (is.character(e)) {
    return(e)
  }
  if (is.call(e) && fn_name(e[[1]]) %in% c("c", "signature")) {
    parts <- lapply(as.list(e)[-1], literal_strings)
    if (any(vapply(parts, is.null, NA))) {
      return(NULL)
    }
    return(unlist(parts))
  }
  NULL
}
call_arg <- function(call, name, pos) {
  # Match the arguments as R would, partial names such as `sig =` and `def =` included,
  # against the formals of the methods function; the call itself is not evaluated
  fun <- get0(
    fn_name(call[[1]]),
    envir = asNamespace("methods"),
    mode = "function"
  )
  if (!is.null(fun)) {
    matched <- tryCatch(match.call(fun, call), error = function(e) NULL)
    if (!is.null(matched)) {
      return(as.list(matched)[[name]])
    }
  }
  a <- as.list(call)[-1]
  nms <- names(a)
  if (!is.null(nms) && name %in% nms) {
    return(a[[name]])
  }
  unnamed <- if (is.null(nms)) seq_along(a) else which(nms == "")
  if (length(unnamed) >= pos) a[[unnamed[[pos]]]] else NULL
}
fun_formals <- function(def) {
  if (is.call(def) && identical(def[[1]], as.name("function"))) {
    return(def[[2]])
  }
  if (is.name(def)) {
    return(top_functions[[as.character(def)]])
  }
  NULL
}

# The signatures of the generics the package defines
for (f in names(parsed)) {
  for (e in parsed[[f]]$exprs) {
    if (is.call(e) && identical(fn_name(e[[1]]), "setGeneric")) {
      g <- literal_strings(call_arg(e, "name", 1))
      sig <- literal_strings(call_arg(e, "signature", 99))
      if (is.null(sig)) {
        sig <- setdiff(names(fun_formals(call_arg(e, "def", 2))), "...")
      }
      if (length(g) == 1 && length(sig) > 0) {
        generic_signatures[[g]] <- sig
      }
      fmls <- fun_formals(call_arg(e, "def", 2))
      if (length(g) == 1 && !is.null(fmls)) {
        generic_defs[[length(generic_defs) + 1]] <- list(
          name = g,
          formals = as.list(fmls)
        )
      }
    }
  }
}

# A method's signature as methods records it: named elements in the order of the generic's signature,
# with ANY for the arguments left out before the last one, and without trailing ANY.
# The generic's signature comes from a setGeneric() in the package's sources or from DBI.
# methods pads a signature with ANY to the length of the longest signature among the generic's methods,
# which depends on the other methods registered and is not reproduced here.
normal_signature <- function(g, sig) {
  if (is.null(sig) || length(g) != 1) {
    return(sig)
  }
  if (!is.null(names(sig)) && any(nzchar(names(sig)))) {
    gen <- generic_signatures[[g]]
    if (is.null(gen) && requireNamespace("DBI", quietly = TRUE)) {
      gen <- tryCatch(
        methods::getGeneric(g, where = asNamespace("DBI"))@signature,
        error = function(e) NULL
      )
    }
    if (is.null(gen) || !all(names(sig)[nzchar(names(sig))] %in% gen)) {
      flag(
        "signature of a ",
        g,
        " method kept as written: generic's signature unknown"
      )
      return(unname(sig))
    }
    full <- rep("ANY", length(gen))
    names(full) <- gen
    pos <- which(!nzchar(names(sig)))
    full[pos] <- sig[pos]
    named <- names(sig)[nzchar(names(sig))]
    full[named] <- sig[named]
    sig <- full
  }
  sig <- unname(sig)
  while (length(sig) > 1 && sig[[length(sig)]] == "ANY") {
    sig <- sig[-length(sig)]
  }
  sig
}

# Tags roxygen derives from a call it sees at top level, written out for a block on NULL
roxygen_tags <- function(call, block, target = NULL, where = "") {
  has <- function(tag) any(grepl(paste0("^#'\\s*@", tag, "\\b"), block))
  describe <- grepl("^#'\\s*@describeIn\\s", block)
  if (any(describe)) {
    flag(
      "@describeIn rewritten as @rdname, without its description, in ",
      where
    )
    block[describe] <- sub(
      "^(#'\\s*)@describeIn\\s+(\\S+).*$",
      "\\1@rdname \\2",
      block[describe]
    )
  }
  name <- fn_name(call[[1]])
  bare_export <- grepl("^#'\\s*@export\\s*$", block)
  tags <- character()
  export <- character()
  if (name %in% c("setClass", "setClassUnion", "setRefClass")) {
    cl <- literal_strings(call_arg(call, "Class", 1))
    if (is.null(cl)) {
      return(NULL)
    }
    if (!has("name")) {
      tags <- c(tags, paste0("#' @name ", cl, "-class"))
    }
    if (!has("docType")) {
      tags <- c(tags, "#' @docType class")
    }
    export <- if (make.names(cl) == cl) {
      paste0("#' @exportClass ", cl)
    } else {
      paste0("#' @rawNamespace exportClasses(\"", cl, "\")")
    }
    if (!is.null(target)) {
      # roxygen exports the generator too, and documents it under its name
      export <- c(export, paste0("#' @export ", target))
      tags <- c(tags, paste0("#' @aliases ", target))
    }
  } else if (name %in% c("setMethod", "setReplaceMethod")) {
    g <- literal_strings(call_arg(call, "f", 1))
    sig <- normal_signature(g, literal_strings(call_arg(call, "signature", 2)))
    if (is.null(g) || is.null(sig)) {
      return(NULL)
    }
    if (name == "setReplaceMethod") {
      g <- paste0(g, "<-")
    }
    if (!has("name")) {
      tags <- c(
        tags,
        paste0("#' @name ", g, ",", paste(sig, collapse = ","), "-method")
      )
    }
    if (!has("usage")) {
      fmls <- method_formals(g, fun_formals(call_arg(call, "definition", 3)))
      if (is.null(fmls)) {
        flag("no usage for ", g, " method: definition not found")
      } else if (grepl("<-$", g) && length(fmls) > 1) {
        # A replacement method, as roxygen writes it: \S4method{names}{Class}(x) <- value
        base <- sub("<-$", "", g)
        tags <- c(
          tags,
          usage_lines(
            paste0("\\S4method{", base, "}{", paste(sig, collapse = ","), "}"),
            fmls[-length(fmls)],
            base,
            paste0(" <- ", names(fmls)[[length(fmls)]])
          )
        )
      } else {
        tags <- c(
          tags,
          usage_lines(
            paste0("\\S4method{", g, "}{", paste(sig, collapse = ","), "}"),
            fmls,
            g
          )
        )
      }
    }
    export <- paste0("#' @exportMethod ", g)
  } else if (name == "setGeneric") {
    g <- literal_strings(call_arg(call, "name", 1))
    if (is.null(g)) {
      return(NULL)
    }
    if (!has("name")) {
      tags <- c(tags, paste0("#' @name ", g))
    }
    if (!has("usage")) {
      fmls <- fun_formals(call_arg(call, "def", 2))
      if (is.null(fmls)) {
        fmls <- top_functions[[g]]
      }
      if (is.null(fmls)) {
        # A generic made from an existing function, such as setGeneric("summary"):
        # the function's formals, from the packages a session attaches by default
        fun <- get0(g, envir = globalenv(), mode = "function")
        if (!is.null(fun)) {
          fmls <- formals(args(fun))
        }
      }
      if (is.null(fmls)) {
        flag("no usage for generic ", g, ": function not found")
      } else {
        tags <- c(tags, usage_lines(g, fmls))
      }
    }
    export <- paste0("#' @export ", g)
  } else {
    return(NULL)
  }
  block <- unlist(
    Map(function(line, bare) if (bare) export else line, block, bare_export),
    use.names = FALSE
  )
  c(block, tags)
}

assign_target <- function(e) {
  if (is.call(e) && fn_name(e[[1]]) %in% c("<-", "=") && is.name(e[[2]])) {
    return(list(name = as.character(e[[2]]), value = e[[3]]))
  }
  NULL
}

moved <- character()
moved_names <- character()
n_moved <- 0
n_block <- 0
runtime <- character()
for (f in names(parsed)) {
  lines <- parsed[[f]]$lines
  exprs <- parsed[[f]]$exprs
  srcrefs <- attr(exprs, "srcref")
  keep <- rep(TRUE, length(lines))
  replacement <- list()
  for (i in seq_along(exprs)) {
    e <- exprs[[i]]
    sr <- srcrefs[[i]]
    calls <- calls_outside_functions(e)
    runtime <- c(runtime, intersect(calls_inside_functions(e), defining))
    def <- any(calls %in% defining)
    query <- any(calls %in% querying)
    target0 <- assign_target(e)
    refs <- names_outside_functions(if (is.null(target0)) e else target0$value)
    dep <- intersect(refs, moved_names)
    if (!def && !query && length(dep) == 0) {
      next
    }
    if (!def && !query) {
      flag(
        "moved for its reference to ",
        paste(dep, collapse = ","),
        " in ",
        f,
        ":",
        sr[[1]]
      )
    }
    if (query && !def) {
      flag(
        "query moved in ",
        f,
        ":",
        sr[[1]],
        " (",
        paste(intersect(calls, querying), collapse = ","),
        ")"
      )
    }
    if ("setRefClass" %in% calls) {
      flag("setRefClass in ", f, ":", sr[[1]])
    }
    first <- sr[[1]]
    last <- sr[[3]]
    others <- vapply(
      srcrefs[-i],
      function(s) s[[3]] >= first && s[[1]] <= last,
      NA
    )
    if (any(others)) {
      flag("shared line in ", f, ":", first, ", not moved")
      next
    }
    text <- as.character(sr, useSource = TRUE)
    # S4_register() defines its S4 class in the caller's environment, which is no longer the namespace
    if ("S4_register" %in% calls && !any(grepl("env\\s*=", text))) {
      n <- length(text)
      text[[n]] <- sub("\\)$", ", env = where)", text[[n]])
    }
    target <- assign_target(e)
    top <- character()
    if (!is.null(target)) {
      text[[1]] <- sub(
        "^`?[A-Za-z.][A-Za-z0-9._]*`?\\s*(<-|=)\\s*",
        "",
        text[[1]]
      )
      text <- c(
        paste0('assign("', target$name, '", ', text[[1]]),
        text[-1]
      )
      text[[length(text)]] <- paste0(text[[length(text)]], ", envir = where)")
      top <- paste0(target$name, " <- NULL")
    }
    # The roxygen block above, which roxygen attaches to this expression across blank lines
    gap <- first - 1
    while (gap >= 1 && grepl("^\\s*$", lines[[gap]])) {
      gap <- gap - 1
    }
    b <- gap
    while (b >= 1 && grepl("^\\s*#'", lines[[b]])) {
      b <- b - 1
    }
    block <- if (b + 1 <= gap) lines[(b + 1):gap] else character()
    new_top <- top
    if (length(block) > 0) {
      n_block <- n_block + 1
      call <- if (is.null(target)) e else target$value
      tagged <- if (is.call(call)) {
        roxygen_tags(call, block, target$name, paste0(f, ":", first))
      }
      if (is.null(tagged)) {
        flag("roxygen block kept unchanged in ", f, ":", first)
        # On the placeholder of an assignment, so that @export still exports it
        new_top <- c(block, if (length(top)) top else "NULL")
      } else {
        new_top <- c(tagged, "NULL", top)
      }
      keep[(b + 1):(first - 1)] <- FALSE
    }
    keep[first:last] <- FALSE
    replacement[[as.character(first)]] <- new_top
    moved <- c(moved, paste0("  # ", f, ":", first), paste0("  ", text))
    if (!is.null(target)) {
      moved_names <- c(moved_names, target$name)
    }
    n_moved <- n_moved + 1
  }
  if (length(replacement) == 0) {
    next
  }
  res <- character()
  for (l in seq_along(lines)) {
    r <- replacement[[as.character(l)]]
    if (!is.null(r)) {
      res <- c(res, r)
    }
    if (keep[[l]]) {
      res <- c(res, lines[[l]])
    }
  }
  writeLines(res, file.path(out, "R", f))
}
if (length(runtime) > 0) {
  flag("defines at run time: ", paste(sort(unique(runtime)), collapse = ","))
}

# .onLoad: call .dbi_define() first. Located with the parse data, so that every way of writing it is seen.
# The parse data counts columns with tabs expanded to multiples of 8; char_index() maps them to characters.
char_index <- function(line, col) {
  chars <- strsplit(line, "")[[1]]
  pos <- 0
  for (k in seq_along(chars)) {
    pos <- if (chars[[k]] == "\t") (pos %/% 8 + 1) * 8 else pos + 1
    if (pos >= col) {
      return(k)
    }
  }
  length(chars)
}
onload_found <- FALSE
onload_patched <- FALSE
for (f in names(parsed)) {
  path <- file.path(out, "R", f)
  exprs <- tryCatch(parse(path, keep.source = TRUE), error = function(e) NULL)
  if (is.null(exprs)) {
    next
  }
  lines <- readLines(path, warn = FALSE)
  pd <- getParseData(exprs)
  srs <- attr(exprs, "srcref")
  edits <- list()
  handled <- 0
  for (i in seq_along(exprs)) {
    e <- exprs[[i]]
    if (
      !is.call(e) ||
        !fn_name(e[[1]]) %in% c("<-", "=", "<<-") ||
        !identical(e[[2]], as.name(".onLoad"))
    ) {
      next
    }
    onload_found <- TRUE
    handled <- handled + 1
    rhs <- e[[3]]
    if (!is.call(rhs) || !identical(rhs[[1]], as.name("function"))) {
      flag(
        ".onLoad in ",
        f,
        ":",
        srs[[i]][[1]],
        " is no function literal: call .dbi_define() from it by hand"
      )
      next
    }
    sr <- srs[[i]]
    top <- pd[
      pd$parent == 0 &
        pd$line1 == sr[[1]] &
        pd$col1 == sr[[5]] &
        pd$terminal == FALSE,
    ]
    kids <- pd[pd$parent == top$id[[1]] & pd$token == "expr", ]
    fun_id <- kids$id[order(kids$line1, kids$col1)][[nrow(kids)]]
    body <- pd[pd$parent == fun_id & pd$token == "expr", ]
    body <- body[order(body$line1, body$col1), ][nrow(body), ]
    edits[[length(edits) + 1]] <- body
  }
  # Any other mention, such as assign(".onLoad", ...) or an .onLoad defined inside if (), is left to a hand edit
  mentions <- sum(pd$text %in% c(".onLoad", "\".onLoad\"", "'.onLoad'"))
  if (mentions > handled) {
    onload_found <- TRUE
    flag(
      ".onLoad mentioned in another form in ",
      f,
      ": call .dbi_define() from it by hand"
    )
  }
  original <- lines
  # From the end of the file, so that earlier positions stay valid
  for (body in rev(edits)) {
    l1 <- body$line1
    c1 <- char_index(lines[[l1]], body$col1)
    l2 <- body$line2
    c2 <- char_index(lines[[l2]], body$col2)
    if (substr(lines[[l1]], c1, c1) == "{") {
      rest <- substring(lines[[l1]], c1 + 1)
      lines[[l1]] <- paste0(
        substr(lines[[l1]], 1, c1),
        "\n  .dbi_define()",
        if (grepl("^\\s*(#.*)?$", rest)) rest else paste0("\n  ", rest)
      )
    } else {
      lines[[l2]] <- paste0(
        substr(lines[[l2]], 1, c2),
        "\n}",
        substring(lines[[l2]], c2 + 1)
      )
      lines[[l1]] <- paste0(
        substr(lines[[l1]], 1, c1 - 1),
        "{\n  .dbi_define()\n  ",
        substring(lines[[l1]], c1)
      )
    }
    onload_patched <- TRUE
  }
  if (length(edits) > 0) {
    writeLines(lines, path)
    if (is.null(tryCatch(parse(path), error = function(e) NULL))) {
      writeLines(original, path)
      flag(
        ".onLoad in ",
        f,
        " could not be patched: call .dbi_define() from it by hand"
      )
    }
  }
}

generated <- c(
  "# Generated by codemod.R of the DBI experiment 2026-11-30-dbi2-release.",
  "# The classes and methods of this package, defined when it loads instead of when it is installed,",
  "# so that they extend the classes of the DBI loaded now. .onLoad calls .dbi_define().",
  ".dbi_define_classes_and_methods <- function(where) {",
  moved,
  "  invisible()",
  "}",
  "",
  ".dbi_define <- function(where = topenv(parent.frame())) {",
  "  # A namespace is sealed after loading: defining again, as a test that calls .onLoad() would, cannot work",
  "  if (environmentIsLocked(where)) {",
  "    return(invisible())",
  "  }",
  '  if ("dbiDefineBackend" %in% getNamespaceExports("DBI")) {',
  '    getExportedValue("DBI", "dbiDefineBackend")(.dbi_define_classes_and_methods, where)',
  "  } else {",
  "    .dbi_define_classes_and_methods(where)",
  "  }",
  "}",
  if (!onload_found) {
    c("", ".onLoad <- function(libname, pkgname) {", "  .dbi_define()", "}")
  }
)
if (n_moved > 0) {
  writeLines(generated, file.path(out, "R", "zzz-dbi-define.R"))
  # Collate field: append the new file
  dlines <- readLines(file.path(out, "DESCRIPTION"))
  ci <- grep("^Collate:", dlines)
  if (length(ci) == 1) {
    end <- ci
    while (end < length(dlines) && grepl("^\\s", dlines[[end + 1]])) {
      end <- end + 1
    }
    dlines <- append(dlines, "    'zzz-dbi-define.R'", after = end)
    writeLines(dlines, file.path(out, "DESCRIPTION"))
  }
} else {
  flag("nothing to move")
}

cat(
  pkg,
  length(files),
  n_moved,
  n_block,
  if (length(flags)) paste(unique(flags), collapse = "; ") else "-",
  sep = "\t"
)
cat("\n")
