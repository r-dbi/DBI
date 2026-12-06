# How many definitions of DBI's classes the methods package's class cache holds, and from which packages,
# after connecting with the S7 probe backend, with whichever probes7 and DBI come first on the library path.
# Also the class definitions in the namespace of probes7.
# Run as: R_LIBS=... Rscript e4-cache.R
suppressPackageStartupMessages(library(DBI))
con <- dbConnect(probes7::ProbeS7())
table <- get(".classTable", envir = asNamespace("methods"))
cat("DBI", format(packageVersion("DBI")), "\n")
for (name in c("DBIObject", "DBIClosable", "DBIConnection")) {
  x <- table[[name]]
  cat(
    "  ",
    name,
    ": ",
    if (is.null(x)) {
      "none"
    } else if (is.list(x)) {
      paste("several, from", paste(names(x), collapse = " and "))
    } else {
      paste("one, from", x@package)
    },
    "\n",
    sep = ""
  )
}
cat(
  "  in the namespace of probes7:",
  ls(asNamespace("probes7"), all.names = TRUE, pattern = "^[.]__C__"),
  "\n"
)
