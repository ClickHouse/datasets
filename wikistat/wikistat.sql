-- Wikipedia pageviews: hourly view counts of every page of every Wikimedia project since 2015 (0.5 trillion rows).
ATTACH TABLE datasets.wikistat UUID 'df35ed72-5d4e-5c11-b44f-e8dc97a2902a'
(
    time DateTime CODEC(Delta, ZSTD(3)),
    project LowCardinality(String),
    subproject LowCardinality(String),
    path String CODEC(ZSTD(3)),
    hits UInt64 CODEC(ZSTD(3)),
    PROJECTION max_time
    (
        SELECT max(time)
    )
)
ENGINE = MergeTree
ORDER BY (path, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 300;
