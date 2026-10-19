-- The load ledger, one row per (hierarchy, newsgroup) loaded.
--
-- A UNIT IS A NEWSGROUP, NOT A TARBALL, and that is the whole point of this table. The archive
-- ships one tarball per hierarchy and `rec.tar.gz` alone is 408 GB; an all-or-nothing load of
-- that would mean a day's work thrown away by one network error. Instead the tar is streamed
-- and each newsgroup inside it is inserted and recorded as it completes, so a restart
-- re-streams the tar - gzip cannot be seeked - but skips every group already in, inserting
-- nothing twice.
--
-- `articles` is what the parser found and `rows_loaded` what query_log says arrived; they must
-- agree or the group is undone.
ATTACH TABLE datasets.textusenet_groups UUID '7ce86e4e-16a3-5d46-aef5-874468d3f411'
(
    hierarchy LowCardinality(String),
    newsgroup LowCardinality(String),           -- as derived from the spool path
    articles UInt64,
    rows_loaded UInt64,
    undated UInt64,
    bytes UInt64,                               -- uncompressed article bytes seen
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
-- No PARTITION BY. Hundreds of thousands of rows at most.
ORDER BY (hierarchy, newsgroup)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
