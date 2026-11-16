-- The catalogue of public RIPE Atlas measurements, one snapshot a day since 2015.
--
-- A row is a measurement *definition*, not a result: what was measured, from how many probes, how
-- often, against what target, and over what period. The built-in measurements - ping, traceroute
-- and DNS against the root servers from every probe, running continuously since 2010 - are the
-- low-numbered ids, and everything above a million is a user's own.
--
-- The results themselves are not in this collection; see the README for why, and for how to fetch
-- the ones you want. This table is what tells you which ones to ask for.
--
-- Historical note from RIPE's own README: before 2025-02-18 a daily dump held the measurements
-- active in the past *two* weeks rather than one, up to 2020-11-11 the dumps were weekly and held
-- every public measurement rather than the active set, and until 2015-08-17 the stop time was
-- wrong - it was filled in with the start time. Any analysis of measurement lifetimes that crosses
-- those dates is reading changes in the dump format as changes in the world.
ATTACH TABLE datasets.atlas_measurements UUID '5266e435-0110-5f9d-9faf-6f21a5825696'
(
    msm_id UInt64,
    snapshot_date Date,
    type LowCardinality(String),                -- ping, traceroute, dns, sslcert, http, ntp, wifi
    af UInt8,                                   -- 4 or 6
    description String,
    dst_addr String,
    dst_name String,
    dst_asn Nullable(UInt32),
    resolved_ips Array(String),
    resolve_on_probe Bool,
    interval_seconds Nullable(UInt32),          -- null for one-off measurements
    packets Nullable(UInt32),
    is_oneoff Bool,
    is_public Bool,
    participant_count Nullable(UInt32),
    status_id UInt8,
    status_name LowCardinality(String),         -- Ongoing, Stopped, Scheduled, ...
    all_scheduling_requests_fulfilled Nullable(Bool),
    creation_time Nullable(DateTime),
    start_time Nullable(DateTime),
    stop_time Nullable(DateTime),
    tags Array(String),

    -- Full-text search over `description`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(description, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX description_text(description) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(description)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (msm_id, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
