-- The trace lines that do not have the shape of any event type, kept verbatim so that nothing of the
-- source is lost: almost all are a query hit that breaks off inside its SHA1 field and runs straight
-- into the next event on the same line. gnutella_events plus these is every complete line.
ATTACH TABLE datasets.gnutella_malformed_lines UUID '5f08cdc6-295d-57e1-8410-385e9c0a7548'
(
    trace Date,
    line String
)
ENGINE = MergeTree
ORDER BY (trace, line)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
