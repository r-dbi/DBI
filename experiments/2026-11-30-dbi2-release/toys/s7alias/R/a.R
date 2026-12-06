# Not a backend: keeps a reference to a class of DBI
conn_class <- DBI::DBIConnection
is_conn <- function(x) S7::S7_inherits(x, conn_class)
