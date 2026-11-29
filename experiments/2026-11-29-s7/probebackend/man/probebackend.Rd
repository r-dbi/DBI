\name{probebackend}
\alias{probebackend}
\alias{Probe}
\alias{probe_dbi_state}
\alias{ProbeDriver-class}
\alias{ProbeConnection-class}
\alias{ProbeResult-class}
\alias{dbConnect,ProbeDriver-method}
\alias{dbDisconnect,ProbeConnection-method}
\alias{dbIsValid,ProbeConnection-method}
\alias{dbIsValid,ProbeResult-method}
\alias{dbSendQuery,ProbeConnection,character-method}
\alias{dbFetch,ProbeResult-method}
\alias{dbHasCompleted,ProbeResult-method}
\alias{dbClearResult,ProbeResult-method}
\alias{dbGetStatement,ProbeResult-method}
\title{Minimal DBI backend}
\usage{
Probe()

probe_dbi_state(con)
}
\arguments{
\item{con}{A connection.}
}
\value{A driver, or a character vector.}
\description{A minimal DBI backend.}
\examples{
con <- DBI::dbConnect(Probe())
DBI::dbGetQuery(con, "SELECT 1")
DBI::dbDisconnect(con)
}
