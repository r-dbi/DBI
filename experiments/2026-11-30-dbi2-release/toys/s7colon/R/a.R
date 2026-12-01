ColonConnection <- S7::new_class(
  "ColonConnection",
  parent = DBI::DBIConnection,
  package = "s7colon"
)
