-- The load ledger for the S3 source tarballs.
--
-- arXiv's corpus is ~11 TB in roughly 500 MB tar files, and every byte is billed to whoever
-- downloads it. A ledger is not just for resuming: it is what stops a rerun paying twice.
ATTACH TABLE datasets.arxiv_tarballs UUID '3f810a65-c727-505a-82da-244a506facc9'
(
    key String,                            -- e.g. src/arXiv_src_2301_001.tar
    kind LowCardinality(String),           -- src or pdf
    yymm String,
    size_bytes UInt64,
    papers_loaded UInt32,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY key
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
