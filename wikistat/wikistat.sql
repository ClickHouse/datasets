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
    ),
    -- Hits of every page by day, by month and over all time, for the questions the main order cannot
    -- answer without reading the whole table: which pages were the most viewed in a period. The history
    -- of one page is a lookup by path and does not need them.
    --
    -- They are used only when the query is written in the same expressions: `toDate(time) = '2026-12-01'`
    -- reads by_day, `time >= '2026-12-01' AND time < '2026-12-02'` reads the table.
    -- A bare today() or yesterday() reads the table too; (SELECT yesterday()) does not.
    -- Built in the parts that were there before them by build-projections.sh.
    PROJECTION by_day
    (
        SELECT toDate(time), project, subproject, path, sum(hits)
        GROUP BY toDate(time), project, subproject, path
    ),
    PROJECTION by_month
    (
        SELECT toStartOfMonth(time), project, subproject, path, sum(hits)
        GROUP BY toStartOfMonth(time), project, subproject, path
    ),
    PROJECTION total
    (
        SELECT project, subproject, path, sum(hits)
        GROUP BY project, subproject, path
    )
)
ENGINE = MergeTree
ORDER BY (path, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
