-- One row per swap: a table rebuilt from a release of its source files and moved in whole.
--
-- Written after the swap. The newest row per table says which build the table holds now; its `rows`
-- is the staging table's count at the moment of the swap, and the monitor checks the table against
-- it and against the per-file rows of the same build in uspto_patents_files.
ATTACH TABLE datasets.uspto_patents_builds UUID '257bb534-1167-55aa-90a6-324302ab1d64'
(
    table_name LowCardinality(String),
    build String,
    release String,
    files UInt32 COMMENT 'Source files the build read',
    rows UInt64 COMMENT 'Rows swapped in',
    swapped_at DateTime
)
ENGINE = MergeTree
ORDER BY (table_name, swapped_at)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Load ledger of uspto_patents: one row per table rebuild that was swapped in';
