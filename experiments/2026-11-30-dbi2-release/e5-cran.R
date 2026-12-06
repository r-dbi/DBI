# E5: how often the packages of e2-packages.txt release on CRAN, from CRAN metadata only:
# the current release from tools::CRAN_package_db(), earlier ones from the CRAN archive listing.
# Also the sentences of CRAN's repository policy on changes that affect other packages.
# Prints no maintainer fields.
# Run as: Rscript e5-cran.R <as-of date, YYYY-MM-DD>
here <- dirname(normalizePath(sub(
  "^--file=",
  "",
  grep("^--file=", commandArgs(FALSE), value = TRUE)
)))
asof <- as.Date(commandArgs(TRUE)[[1]])
ours <- c(
  "RSQLite",
  "RPostgres",
  "RMariaDB",
  "odbc",
  "bigrquery",
  "adbi",
  "duckdb"
)
pkgs <- read.table(file.path(here, "e2-packages.txt"), comment.char = "#")[[1]]

db <- tools::CRAN_package_db()
db <- db[
  db$Package %in% pkgs,
  c("Package", "Version", "Published", "URL", "BugReports")
]
cat("CRAN_package_db() on", format(Sys.Date()), "; as of", format(asof), "\n\n")

cat(
  "### URL and BugReports of the packages maintained in the r-dbi organization, and duckdb\n"
)
for (p in ours) {
  r <- db[db$Package == p, ]
  cat(
    p,
    ": URL ",
    gsub("\\s+", " ", r$URL),
    "; BugReports ",
    r$BugReports,
    "\n",
    sep = ""
  )
}
cat("\n")

archive_dates <- function(p) {
  url <- paste0("https://cran.r-project.org/src/contrib/Archive/", p, "/")
  lines <- tryCatch(
    suppressWarnings(readLines(url, warn = FALSE)),
    error = function(e) character()
  )
  m <- regmatches(
    lines,
    regexec(
      paste0(
        'href="',
        p,
        '_([^"]+)\\.tar\\.gz".*?([0-9]{4}-[0-9]{2}-[0-9]{2})'
      ),
      lines
    )
  )
  m <- m[lengths(m) == 3]
  data.frame(
    version = vapply(m, `[[`, "", 2),
    date = as.Date(vapply(m, `[[`, "", 3))
  )
}

rows <- list()
cat(
  "### Releases per package: first release, releases in the five years before the as-of date,\n"
)
cat("### median days between those releases, days since the last release\n")
for (p in pkgs) {
  r <- db[db$Package == p, ]
  if (nrow(r) == 0) {
    cat(p, ": not on CRAN now\n")
    next
  }
  a <- archive_dates(p)
  dates <- sort(c(a$date, as.Date(r$Published)))
  dates <- dates[dates <= asof]
  recent <- dates[dates > asof - 5 * 365]
  gaps <- as.numeric(diff(recent))
  since <- as.numeric(asof - max(dates))
  rows[[p]] <- data.frame(
    package = p,
    ours = p %in% ours,
    releases5y = length(recent),
    median_gap = if (length(gaps)) stats::median(gaps) else NA,
    since = since
  )
  cat(
    p,
    ": first ",
    format(min(dates)),
    ", ",
    length(recent),
    " in five years, median gap ",
    if (length(gaps)) stats::median(gaps) else "-",
    " days, last ",
    format(max(dates)),
    " (",
    since,
    " days ago)\n",
    sep = ""
  )
}
res <- do.call(rbind, rows)
cat("\n### Summary\n")
for (g in list(
  list("all", res),
  list("ours", res[res$ours, ]),
  list("others", res[!res$ours, ])
)) {
  d <- g[[2]]
  cat(
    g[[1]],
    ": ",
    nrow(d),
    " packages; median releases in five years ",
    stats::median(d$releases5y),
    "; median of the median gaps ",
    stats::median(d$median_gap, na.rm = TRUE),
    " days\n",
    sep = ""
  )
  for (w in c(4, 8, 13, 26, 52, 104)) {
    cat(
      "  released within the last ",
      w,
      " weeks: ",
      sum(d$since <= 7 * w),
      " of ",
      nrow(d),
      "\n",
      sep = ""
    )
  }
}
# The share of packages that released at least once in a window of w weeks,
# averaged over windows ending every 30 days in the five years before the as-of date:
# the chance that a package releases within a notice period of that length without being asked.
cat(
  "\n### Share of packages with a release within a window, averaged over windows in the last five years\n"
)
all_dates <- lapply(pkgs[pkgs %in% db$Package], function(p) {
  a <- archive_dates(p)
  sort(c(a$date, as.Date(db$Published[db$Package == p])))
})
ends <- seq(asof - 5 * 365 + 365, asof, by = 30)
for (w in c(4, 8, 13, 26, 52)) {
  share <- vapply(
    ends,
    function(e) {
      mean(vapply(all_dates, function(d) any(d > e - 7 * w & d <= e), NA))
    },
    0
  )
  cat("  ", w, " weeks: ", round(100 * mean(share)), " %\n", sep = "")
}

cat(
  "\n### CRAN Repository Policy, sentences on changes that affect other packages\n"
)
pol <- readLines(
  "https://cran.r-project.org/web/packages/policies.html",
  warn = FALSE
)
text <- gsub("<[^>]+>", "", paste(pol, collapse = " "))
text <- gsub("&rsquo;|&lsquo;", "'", gsub("&ldquo;|&rdquo;|&quot;", "\"", text))
text <- gsub("\\s+", " ", text)
sentences <- trimws(strsplit(text, "(?<=[.])\\s+(?=[A-Z])", perl = TRUE)[[1]])
keep <- grepl(
  "reverse dep|other packages|break|2 weeks|API|strong dependencies",
  sentences
)
cat(paste0("- ", sentences[keep]), sep = "\n")
v <- regmatches(
  text,
  regexpr("Version \\$?Revision: [0-9]+ \\$?|Last updated[^.]*", text)
)
cat("\n", v, "\n")
