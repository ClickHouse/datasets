-- MBTA GTFS schedule archive, lines.txt: MBTA extension: lines that group routes (e.g. the Green Line over its branches). Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_lines UUID 'f761cce7-a3dc-50b8-8c69-a433becbc077'
(
    line_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    line_color LowCardinality(String),
    line_desc String,
    line_long_name String,
    line_short_name String,
    line_sort_order Nullable(Int32),
    line_text_color LowCardinality(String),
    line_url String,
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (line_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
