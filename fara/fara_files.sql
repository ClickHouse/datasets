-- Which bulk files each build read: one row per file per build.
--
-- The FARA Unit regenerates its four bulk files every day, in full. Every table here is rebuilt
-- from them through a staging table and swapped in whole, so this records the Last-Modified of
-- each file, the records the loader parsed out of it and the rows it inserted. Written after the
-- swaps; a crash in between costs a repeated build, never a double count, because nothing appends.
ATTACH TABLE datasets.fara_files UUID '1412ee61-1be3-5cf8-8564-3a2e7f05264c'
(
    file LowCardinality(String) COMMENT 'Registrants, ForeignPrincipals, ShortForms or RegistrantDocs',
    last_modified DateTime COMMENT 'The file''s Last-Modified header',
    bytes UInt64 COMMENT 'Size of the unzipped CSV',
    records UInt64 COMMENT 'Records the loader parsed from the CSV',
    rows UInt64 COMMENT 'Rows the insert wrote, from query_log',
    loaded_at DateTime COMMENT 'The build; every file of one build shares it'
)
ENGINE = ReplacingMergeTree
ORDER BY (loaded_at, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
