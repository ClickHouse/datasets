-- Which nightly export of Open Food Facts each load came from.
--
-- The export has no date in its name - it is always `openfoodfacts-products.jsonl.gz` - so its
-- identity is what the HTTP headers of the S3 object say: the ETag and the Last-Modified. The
-- daily update compares the ETag against this table and exits without downloading 14 GB when it
-- is already here.
--
-- The row is written after the swap. That is safe for a loader that replaces its table rather
-- than appending to it: a crash between the two costs a repeated download, never a double count.
ATTACH TABLE datasets.openfoodfacts_snapshots UUID 'c0d3a002-3c36-5734-afe2-903d5fb31d0c'
(
    etag String,
    last_modified DateTime,
    compressed_bytes UInt64,
    products UInt64 COMMENT 'Rows loaded',
    codes UInt64 COMMENT 'Distinct barcodes among them',
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY etag
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
