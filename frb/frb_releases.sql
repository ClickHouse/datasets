-- The eighteen statistical releases, and the loader's ledger.
--
--     SELECT release, name, series, observations, first, last FROM datasets.frb_releases FINAL
--     ORDER BY observations DESC
--
-- `prepared` is the Board's own timestamp from inside the file, which is when the release was
-- generated rather than when this was loaded - the two together say how stale the snapshot is.
ATTACH TABLE datasets.frb_releases UUID '4dfebd51-e768-5ab5-b9e7-bc6f965c26b4'
(
    release LowCardinality(String),             -- 'H15', 'Z1', 'G17'
    name String,                                -- 'H.15 Selected Interest Rates'
    prepared DateTime('UTC'),                   -- from the file's own header
    series UInt32,
    observations UInt64,
    first Date32,
    last Date32,
    bytes UInt64,                               -- the zip, as downloaded
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY release
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
