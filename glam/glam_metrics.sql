-- GLAM: Mozilla's aggregated Firefox telemetry. One row is one metric's distribution for one
-- build of one channel, as reported by every Firefox that sent it.
--
-- This is the Firefox counterpart to `crux` and `rum_archive`, and the only one of the three that
-- measures the browser itself rather than the pages it loads: garbage collection pauses, memory
-- use, startup time, page load broken down by phase. Mozilla publishes it openly at
-- glam.telemetry.mozilla.org with no credentials of any kind.
--
-- Distributions, not summaries. Each row carries the whole histogram plus nine percentiles, so
-- "what did the 99th percentile of GC pause time do across the last hundred nightlies" is a
-- single scan. The percentiles are Mozilla's own, computed over the full client population
-- before aggregation - not recoverable from the histogram, which is why both are kept.
--
-- Legacy desktop telemetry is NOT here, and cannot be: Firefox migrated to Glean, and GLAM stopped
-- serving the old `firefox` product. Every probe in its 6,537-entry legacy dictionary now returns
-- "no documents found". What remains is Glean, under two products - `fog` for desktop and `fenix`
-- for Android - whose metrics come from the firefox-desktop, fenix and shared gecko repositories.
ATTACH TABLE datasets.glam_metrics UUID 'd4676e02-c488-52fe-8789-51561b71b2e2'
(
    product LowCardinality(String),        -- 'fog' (Firefox Desktop) or 'fenix' (Firefox Android)
    channel LowCardinality(String),        -- nightly, beta, release
    metric String,                         -- Glean name with dots flattened to underscores
    -- Set only for labeled metrics, where one metric carries a distribution per label; empty
    -- otherwise. Part of the sort key because it is part of a row's identity.
    metric_key String,
    metric_type LowCardinality(String),    -- timing_distribution, custom_distribution, counter...
    os LowCardinality(String),             -- '*' for all, or a specific platform
    ping_type LowCardinality(String),      -- 'metrics'; GLAM serves no baseline aggregates
    app_id LowCardinality(String),
    version UInt16,                        -- Firefox major version
    build_id String,                       -- YYYYMMDDHH
    build_date DateTime,
    revision String,
    -- How GLAM combined per-client values before aggregating: summed_histogram, avg, max...
    client_agg_type LowCardinality(String),
    total_users UInt64,                    -- clients contributing to this row
    sample_count UInt64,                   -- individual samples behind it

    -- The normalised distribution: density per bucket, summing to about 1.
    --
    -- `bucket` is a String because GLAM's buckets are not always numbers. A timing_distribution
    -- buckets by milliseconds and a memory_distribution by bytes, but a boolean or labeled metric
    -- buckets by label - 'always', 'never' - so the column holds GLAM's key verbatim. Numeric
    -- buckets are stored in numeric order (lexical order would put "10" before "9"), so
    -- `toFloat64OrNull(bucket)` is safe and the array is a distribution rather than a bag.
    histogram Nested(bucket String, density Float64),
    -- The same distribution unnormalised - raw counts, so buckets can be summed across rows.
    non_norm_histogram Nested(bucket String, count Float64),

    -- Mozilla's percentiles over the client population, as columns rather than a map because
    -- "p99 of this metric over time" is the question this dataset exists to answer.
    p0_1 Nullable(Float64), p1 Nullable(Float64), p5 Nullable(Float64), p25 Nullable(Float64),
    p50 Nullable(Float64), p75 Nullable(Float64), p95 Nullable(Float64), p99 Nullable(Float64),
    p99_9 Nullable(Float64),
    -- The same percentiles computed on the unnormalised distribution.
    nn_p0_1 Nullable(Float64), nn_p1 Nullable(Float64), nn_p5 Nullable(Float64),
    nn_p25 Nullable(Float64), nn_p50 Nullable(Float64), nn_p75 Nullable(Float64),
    nn_p95 Nullable(Float64), nn_p99 Nullable(Float64), nn_p99_9 Nullable(Float64),

    retrieved_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(retrieved_at)
-- A metric's history is the query; the build is the x-axis. Mirrors how GLAM itself is read.
--
-- Two columns are in the key that look like attributes but are part of a row's identity, and
-- both were found by reconciling rows inserted against rows stored rather than by reading:
--
--   client_agg_type  GLAM returns the same metric and build once per way of collapsing a client's
--                    values before aggregating. a11y_hcm_background's 445 nightly rows are 89
--                    builds x {sum, max, min, avg, ...}. Omitting it collapsed 716 of 1,879 rows.
--   version          a build_id can belong to two versions - 2026092416 appears under both 158
--                    and 159, a build spanning a version bump. Omitting it collapsed 3 more.
--
-- With both, 1,745 fetched rows are 1,745 distinct keys exactly.
ORDER BY (product, channel, metric, metric_key, os, ping_type, client_agg_type, build_id, version)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
