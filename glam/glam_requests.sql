-- The request ledger: one row per (product, channel, metric) asked of the GLAM API.
--
-- Most metrics return nothing. GLAM only aggregates what it can make a distribution of, while the
-- metric universe here is every Glean metric those products declare - events, strings and UUIDs
-- included. Recording the empty answers is the point: without it every rerun would ask GLAM the
-- same thirty thousand pointless questions, and this is someone else's public service.
ATTACH TABLE datasets.glam_requests UUID 'c10609c2-b707-5b23-af65-b62a82b64823'
(
    product LowCardinality(String),
    channel LowCardinality(String),
    metric String,
    rows_loaded UInt32,        -- 0 means GLAM has no aggregate for it, which is the common case
    fetched_at DateTime
)
ENGINE = ReplacingMergeTree(fetched_at)
ORDER BY (product, channel, metric)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
