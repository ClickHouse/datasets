-- The load ledger: one row per precompiled file in the published tables, from GRO.data's own
-- metadata (dataset version, file id, size, MD5) and the loader's counts.
--
-- The tables are rebuilt whole whenever any compilation's version on GRO.data changes, so every
-- row here carries the same loaded_at. `data_rows` and `value_rows` are what the parser read from the
-- file and the insert wrote; the monitor reconciles them with georoc_samples and georoc_values.
ATTACH TABLE datasets.georoc_files UUID 'fb81bea9-f61c-5df5-ba9c-c8e5afe8ff99'
(
    compilation LowCardinality(String),
    doi LowCardinality(String) COMMENT 'the compilation''s DOI, doi:10.25625/...',
    version String COMMENT 'the compilation''s version on GRO.data, e.g. 13.0',
    file String,
    file_id UInt32 COMMENT 'GRO.data''s datafile id',
    file_doi String,
    md5 String,
    size UInt64,
    data_rows UInt32 COMMENT 'data rows read from the file',
    value_rows UInt32 COMMENT 'non-empty quantity cells read from the file',
    reference_entries UInt32 COMMENT 'entries in the file''s References section',
    loaded_at DateTime
)
ENGINE = MergeTree
ORDER BY (compilation, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
