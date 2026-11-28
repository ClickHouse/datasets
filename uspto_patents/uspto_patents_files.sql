-- The load ledger: one row per source file per build of a table.
--
-- A build is one complete rebuild of one table from the files the Open Data Portal listed at the
-- time; `release` is a hash of those files' names, sizes and modified times, and a table is rebuilt
-- when it changes. Each row has two counts taken independently: `source_rows`, the records in the
-- file counted by quote parity without ClickHouse, and `loaded_rows`, what query_log says the insert
-- wrote. The loader refuses a file unless they agree and the staging table agrees with both.
--
-- Only builds that also have a row in uspto_patents_builds were swapped in; a file row of any other
-- build belongs to a build that was interrupted or is still running.
ATTACH TABLE datasets.uspto_patents_files UUID 'fdee66e4-40ed-54db-b4b0-9df5ea918d3c'
(
    table_name LowCardinality(String),
    build String COMMENT '<release>-<unix time the build started>',
    release String COMMENT 'Hash of the names, sizes and modified times of the table''s source files',
    product LowCardinality(String) COMMENT 'Open Data Portal product: PVGPATDIS, PVPGPUBDIS, PVGPATTXT, PVPGPUBTXT, ECORSEXC',
    file String COMMENT 'Source file name, e.g. g_claims_2024.tsv.zip',
    file_year UInt16 COMMENT 'The year in the file name for a yearly long-text file, 0 otherwise',
    bytes UInt64 COMMENT 'Size of the zip as the portal lists it',
    modified String COMMENT 'The portal''s modified time for the file, as given',
    source_rows UInt64 COMMENT 'Records in the file, counted without ClickHouse',
    loaded_rows UInt64 COMMENT 'Rows the insert wrote, from query_log',
    loaded_at DateTime
)
ENGINE = MergeTree
ORDER BY (table_name, build, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Load ledger of uspto_patents: one row per source file per build';
