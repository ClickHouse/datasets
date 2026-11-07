-- The loader's ledger: one row a digitisation batch, written after that batch's pages are in.
--
-- The archive is 3,064 tarballs and about 2.7 TB, so the load is resumable and this is what it
-- resumes from. It is also the only place the per-batch page count is recorded, which is what
-- the monitor compares the pages table against.
ATTACH TABLE datasets.chronicling_america_batches UUID '2aef4d7f-8f27-5b6c-88c2-03579cfe2af0'
(
    batch LowCardinality(String),
    pages UInt32,
    text_bytes UInt64 COMMENT 'Uncompressed OCR, before ClickHouse compresses it',
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY batch
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
