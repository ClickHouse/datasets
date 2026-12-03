-- Which abuse.ch exports each build read: one row per export per build.
--
-- Every table here is rebuilt in full from its export through a staging table and swapped in, so
-- this records each export's own "Last updated" time, the entries its footer announced, the rows
-- the loader parsed and the rows the insert wrote. Written after the swaps; a crash in between
-- costs a repeated build, never a double count, because nothing appends.
ATTACH TABLE datasets.abuse_ch_files UUID 'e7bf0ce2-4904-5ff0-b39b-194c1a359f7d'
(
    export LowCardinality(String) COMMENT 'feodo, sslbl, ja3 or yaraify',
    last_updated Nullable(DateTime) COMMENT 'The export''s own "Last updated" line; NULL for the YARA archive, which has none',
    bytes UInt64 COMMENT 'Size of the download',
    announced Nullable(UInt64) COMMENT 'Entries the export''s "# END" footer announces; NULL for the YARA archive',
    records UInt64 COMMENT 'Rows the loader parsed out of the export',
    rows UInt64 COMMENT 'Rows the insert wrote, from query_log',
    loaded_at DateTime COMMENT 'The build; every export of one build shares it'
)
ENGINE = ReplacingMergeTree
ORDER BY (loaded_at, export)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
