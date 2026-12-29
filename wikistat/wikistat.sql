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
    -- Hits of every page by month and over all time, for the questions the main order cannot answer
    -- without reading the whole table: which pages were the most viewed. The history of one page is a
    -- lookup by path and does not need them.
    --
    -- They are used only when the query is written in the same expressions: `toStartOfMonth(time) =
    -- '2026-12-01'` reads by_month, `time >= '2026-12-01' AND time < '2027-01-01'` reads the table.
    -- A bare today() reads the table too; (SELECT today()) does not.
    --
    -- There is no projection by day. It repeats the name of a page for every day it was viewed, and in a
    -- part of 80 billion rows the names came to 158 GiB, where the source part has them in 5 GiB. An
    -- object on R2 ends at 10,000 uploads of 16 MiB, 156 GiB, and four parts failed on that after 60 hours.
    -- Built in the parts that were there before them by build-projections.sh.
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
