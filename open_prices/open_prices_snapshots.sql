-- Which daily export of Open Prices each load came from.
--
-- The export is a single prices.parquet in the openfoodfacts/open-prices dataset on Hugging Face,
-- overwritten in place. Its identity is the content hash Hugging Face reports for the file
-- (`x-linked-etag`, a SHA-256), so the daily update downloads only when that has changed.
--
-- Written after the swap. A load replaces the table rather than appending to it, so a crash
-- between the two costs a repeated download, never a double count.
ATTACH TABLE datasets.open_prices_snapshots UUID '3909b8a2-ffe3-59d7-b4c5-c8204c8f4108'
(
    etag String COMMENT 'SHA-256 of prices.parquet as Hugging Face reports it',
    repo_commit String COMMENT 'The dataset repository commit the file came from',
    bytes UInt64,
    prices UInt64 COMMENT 'Rows loaded',
    newest_created DateTime64(3, 'UTC') COMMENT 'The newest price in the export',
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY etag
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
