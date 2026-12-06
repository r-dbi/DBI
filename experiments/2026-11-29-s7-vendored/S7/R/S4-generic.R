#' Make an S7 generic available as an S4 generic
#'
#' @description
#' `S4_generic()` creates an S4 generic of the same name and formals as an S7
#' generic, in the package that calls it, and links the two.
#' This lets a package move a generic from S4 to S7 while packages that were
#' installed against the S4 generic keep working without reinstalling:
#'
#' * The package exports the S4 generic under the generic's name, so
#'   `exportMethods()`, `importMethodsFrom()` and `setMethod()` in other
#'   packages keep finding an S4 generic.
#' * The S4 generic runs the S7 generic's body, with `S7_dispatch()` replaced
#'   by `standardGeneric()`, so S4 dispatch runs first and finds the methods
#'   registered with `setMethod()`.
#' * When S4 dispatch finds no method, the S4 default method dispatches on the
#'   S7 generic's methods, without running the generic's body again.
#' * [method<-], [method()] and [method_explain()] with the S4 generic use the
#'   S7 generic, so S7 methods, for S7 classes and for S4 classes alike, live
#'   in the S7 generic's method table.
#'
#' Methods registered with `setMethod()` take precedence over S7 methods,
#' even for a less specific class, so the package that owns the generic should
#' register all of its own methods with [method<-].
#'
#' @param generic An S7 generic created with [new_generic()].
#' @param env Environment where the S4 generic will be created.
#' @returns The S4 generic, invisibly. It is also assigned in `env`'s
#'   top-level environment under the generic's name.
#' @export
#' @examples
#' area7 <- new_generic("area", "shape")
#' S4_generic(area7)
#' methods::setClass("Square4", slots = c(side = "numeric"))
#' methods::setMethod("area", "Square4", function(shape) shape@side^2)
#' Circle := new_class(properties = list(r = class_numeric))
#' method(area, Circle) <- function(shape) pi * shape@r^2
#' area(methods::new("Square4", side = 2))
#' area(Circle(r = 1))
S4_generic <- function(generic, env = parent.frame()) {
  if (!is_S7_generic(generic)) {
    msg <- sprintf(
      "`generic` must be an S7 generic, not a %s.",
      obj_desc(generic)
    )
    stop2(msg)
  }
  where <- topenv(env)
  name <- generic@name

  def <- function() NULL
  formals(def) <- formals(generic)
  body(def) <- S4_generic_body(body(generic), name)
  environment(def) <- environment(generic)

  # The S4 default method dispatches on the S7 generic's methods table,
  # reading the arguments from its own frame as S7_dispatch() does.
  forward <- function() NULL
  formals(forward) <- formals(generic)
  body(forward) <- as.call(list(S7_dispatch_generic, generic))
  environment(forward) <- where

  methods::setGeneric(
    name,
    def = def,
    useAsDefault = forward,
    signature = generic@dispatch_args,
    where = where
  )
  S4 <- methods::getGeneric(name, where = where)
  assign(".S7_generic", generic, envir = environment(S4))
  invisible(S4)
}

# The S7 generic linked to an S4 generic by S4_generic(), or NULL.
S4_generic_S7 <- function(x) {
  if (!is_S4_generic(x)) {
    return(NULL)
  }
  env <- environment(x)
  if (is.null(env)) {
    return(NULL)
  }
  generic <- get0(".S7_generic", envir = env, inherits = FALSE)
  if (is_S7_generic(generic)) generic
}

# Replaces each S7_dispatch() call in the body of an S7 generic
# by a call to standardGeneric().
S4_generic_body <- function(body, name) {
  found <- FALSE
  replace <- function(x) {
    if (!is.call(x)) {
      return(x)
    }
    if (
      identical(x, quote(S7_dispatch())) ||
        identical(x, quote(S7::S7_dispatch()))
    ) {
      found <<- TRUE
      return(call("standardGeneric", name))
    }
    for (i in seq_along(x)) {
      if (is.call(x[[i]])) {
        x[[i]] <- replace(x[[i]])
      }
    }
    x
  }
  body <- replace(body)
  if (!found) {
    stop2("The body of `generic` must call `S7_dispatch()`.")
  }
  body
}

# Like S7_dispatch(), for a generic other than the calling function.
S7_dispatch_generic <- function(generic) {
  .External2(method_call_, generic, sys.frame(-1L), NULL)
}
