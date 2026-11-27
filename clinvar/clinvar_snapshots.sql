-- Which publication of each ClinVar file a load came from. Both tables are replaced, so the
-- newest row per table describes it; written after the swap.
ATTACH TABLE datasets.clinvar_snapshots UUID '06fb7590-ee77-5da7-94f1-bc0de5ff68ac'
(
    table_name LowCardinality(String),
    source_modified DateTime,
    source_rows UInt64 COMMENT 'Data lines in the file, counted separately from the insert',
    rows UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (table_name, source_modified)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
