# At top level: frozen at installation, including what it inherits through probeload
setClass("UserTopConnection", contains = "ProbeLoadConnection")

# At load time, after loading probeload from this .onLoad
.onLoad <- function(libname, pkgname) {
  requireNamespace("probeload", quietly = TRUE)
  setClass(
    "UserLoadConnection",
    contains = "ProbeLoadConnection",
    where = topenv()
  )
}

new_top <- function() new("UserTopConnection", state = new.env())
new_load <- function() new("UserLoadConnection", state = new.env())
