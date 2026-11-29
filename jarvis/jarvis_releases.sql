-- The load ledger: one row per JARVIS dataset file loaded.
--
-- A table is rebuilt when the newest file of any of its datasets on figshare (by file id - figshare
-- gives a new version a new id) differs from the one in its last ledger row. `rows` is the number of
-- records in the file, counted separately from the insert; `md5` is figshare's own checksum, which
-- the download was verified against.
ATTACH TABLE datasets.jarvis_releases UUID 'c9989bee-cf53-51e6-aa4f-448dd2967764'
(
    dataset LowCardinality(String) COMMENT 'The jarvis-tools dataset name: dft_3d, dft_2d, jff, supercon_3d, ...',
    table_name LowCardinality(String),
    article_id UInt64 COMMENT 'figshare article, https://doi.org/10.6084/m9.figshare.<article_id>',
    file_id UInt64 COMMENT 'figshare file, https://ndownloader.figshare.com/files/<file_id>',
    file_name String,
    md5 String,
    bytes UInt64 COMMENT 'Size of the zip as downloaded',
    rows UInt64,
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = MergeTree
ORDER BY (dataset, loaded_at)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
