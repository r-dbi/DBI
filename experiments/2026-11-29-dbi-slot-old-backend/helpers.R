# Shared by the scripts of this experiment.
# p() prints an expression, then its value if visible, or the message of the error or warning it signals.
# Every expression is evaluated in the global environment, so later ones can refer to earlier results.

p <- function(expr) {
  p_lang(substitute(expr))
}

# p() for an expression built with bquote()
p_lang <- function(lang) {
  code <- deparse(lang, width.cutoff = 100L)
  cat(paste0(c("> ", rep("+ ", length(code) - 1L)), code), sep = "\n")
  withCallingHandlers(
    tryCatch(
      {
        out <- utils::capture.output(
          value <- withVisible(eval(lang, globalenv()))
        )
        if (length(out) > 0L) {
          cat(out, sep = "\n")
        }
        if (value$visible) {
          print(value$value)
        } else {
          cat("(invisible, no error)\n")
        }
      },
      error = function(e) cat("Error: ", conditionMessage(e), "\n", sep = "")
    ),
    warning = function(w) {
      cat("Warning: ", conditionMessage(w), "\n", sep = "")
      invokeRestart("muffleWarning")
    },
    message = function(m) {
      cat("Message: ", conditionMessage(m), sep = "")
      invokeRestart("muffleMessage")
    }
  )
  invisible()
}

section <- function(title) {
  cat("\n## ", title, "\n\n", sep = "")
}

# Which DBI is loaded, and whether its classes have the `.dbi` slot
show_dbi <- function() {
  section("DBI")
  p(packageVersion("DBI"))
  p(substr(packageDescription("DBI")$RemoteSha, 1, 7))
  p(slotNames("DBIConnection"))
  p(slotNames("DBIResult"))
  p(isVirtualClass("DBIConnection"))
}
