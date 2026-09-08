-- One row per repository fetched: the manifest of what the mirror actually covers, and the thing the
-- loader consults to know where it got to. A repo that failed keeps its error here rather than
-- disappearing, so a gap in the mirror is visible instead of silent.
ATTACH TABLE datasets.bluesky_car_repos UUID '2e5bebde-a4c3-5041-99d1-50fbd2490e88'
(
    did String,
    pds LowCardinality(String),              -- the host serving this repository
    rev String,                              -- repo revision at fetch time
    head String,                             -- CID of the commit
    car_bytes UInt64,
    record_count UInt32,
    fetched_at DateTime,
    error String                             -- empty when the fetch succeeded
)
ENGINE = ReplacingMergeTree(fetched_at)
ORDER BY did
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
