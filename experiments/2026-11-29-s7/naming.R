# Question 1: the S4 name under which S4_register() registers an S7 class.
# With the default `package`, the name is prefixed,
# and an S4 class that says `contains = "DBIConnection"` no longer finds it;
# with `package = NULL`, the S4 name is the bare class name.
# Run as: Rscript naming.R
library(S7)
for (package in list("DBI", NULL)) {
  env <- new.env()
  local(envir = env, {
    DBIObject <- new_class("DBIObject", package = package, abstract = TRUE)
    DBIConnection <- new_class(
      "DBIConnection",
      parent = DBIObject,
      package = package,
      abstract = TRUE
    )
    S4_register(DBIObject)
    S4_register(DBIConnection)
  })
  cat("\n## package =", deparse(package), "\n")
  cat("S4_contains(DBIConnection):", S4_contains(env$DBIConnection, env), "\n")
  r <- tryCatch(
    {
      setClass("BackendConnection", contains = "DBIConnection", where = env)
      con <- new(getClass("BackendConnection", where = env))
      paste0(
        "is(con, \"DBIConnection\"): ",
        is(con, "DBIConnection"),
        "; inherits(con, \"DBIConnection\"): ",
        inherits(con, "DBIConnection")
      )
    },
    error = function(e) {
      paste(
        "setClass(contains = \"DBIConnection\"): error:",
        conditionMessage(e)
      )
    }
  )
  cat(r, "\n")
  if (isClass("BackendConnection", where = env)) {
    removeClass("BackendConnection", where = env)
  }
}
