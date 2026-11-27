-- Which BioGRID release is loaded. One row per load; the table is replaced, so the newest row
-- describes it.
ATTACH TABLE datasets.biogrid_releases UUID '2be6aec0-a8bc-54b0-b241-9039fbd8ede3'
(
    version String COMMENT 'e.g. 5.0.263',
    source_rows UInt64 COMMENT 'Data lines of the file',
    rows UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY version
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
