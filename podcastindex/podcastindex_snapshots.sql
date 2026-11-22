-- Which snapshot of the Podcast Index database each load came from.
--
-- The published file has no version in its name - it is always `podcastindex_feeds.db.tgz` - so
-- the only identity it has is what the HTTP headers say: the ETag and the Last-Modified of the
-- object. That is what this records, and it is what the daily update compares against to decide
-- whether there is anything new to download. A run that finds its ETag already here exits
-- without pulling 1.8 GB.
--
-- The row is written after the swap, not before. That is safe here, unlike in the append-style
-- loaders in this collection: the load replaces the table rather than adding to it, so a crash
-- between the insert and the ledger costs a repeated download and nothing else. There is no way
-- for it to produce a double row count.
ATTACH TABLE datasets.podcastindex_snapshots UUID '27e4b2bd-a21a-5df0-9746-43022f881678'
(
    etag String,
    last_modified DateTime,
    compressed_bytes UInt64,
    feeds UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY etag
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
