\name{probes7}
\alias{probes7}
\alias{ProbeS7}
\title{Minimal S7 DBI backend}
\usage{
ProbeS7()
}
\value{A driver.}
\description{A minimal DBI backend with S7 classes.}
\examples{
con <- DBI::dbConnect(ProbeS7())
DBI::dbGetQuery(con, "SELECT 1")
DBI::dbDisconnect(con)
}
