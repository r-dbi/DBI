\name{probeload}
\alias{probeload}
\alias{Probe}
\alias{probe_dbi_state}
\alias{ProbeLoadDriver-class}
\alias{ProbeLoadConnection-class}
\alias{ProbeLoadResult-class}
\alias{dbConnect,ProbeLoadDriver-method}
\alias{dbDisconnect,ProbeLoadConnection-method}
\alias{dbIsValid,ProbeLoadConnection-method}
\alias{dbIsValid,ProbeLoadResult-method}
\alias{dbSendQuery,ProbeLoadConnection,character-method}
\alias{dbFetch,ProbeLoadResult-method}
\alias{dbHasCompleted,ProbeLoadResult-method}
\alias{dbClearResult,ProbeLoadResult-method}
\alias{dbGetStatement,ProbeLoadResult-method}
\title{Minimal DBI backend with classes defined at load time}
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
