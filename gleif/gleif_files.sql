-- Which source files each GLEIF build read, and how many rows it loaded from them.
--
-- One row per file per build. kind is lei2, rr or repex for the golden copy (source_version is
-- its publish date, stated_rows the record count the publishes API gives for it), or the mapping
-- API's name for a mapping file (source_version is the file's id). Every table is rebuilt whole
-- and swapped in, and the row is written after the swap, so a crash in between costs one
-- repeated build, never a double count. The newest row of each kind matches the table.
ATTACH TABLE datasets.gleif_files UUID '43bc558d-2bd0-528b-a1ad-52930edf4ca8'
(
    kind LowCardinality(String),
    table LowCardinality(String),
    source_version String,
    file_name String,
    url String,
    bytes UInt64,
    stated_rows UInt64 COMMENT 'What the source says the file holds; 0 where it does not say',
    rows UInt64 COMMENT 'Rows loaded from the file',
    loaded_at DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY (kind, loaded_at)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
