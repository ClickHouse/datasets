-- Every stream check Radio Browser has run since this collection started collecting them: one row
-- each time one of its checker workers connected to a station's stream to see whether it plays.
--
-- Each station is checked about every ten days (measured on 2026-11-28: the median gap between a
-- station's two most recent checks was 14,405 minutes), in sweeps that check most of the directory
-- within a day or two. The server keeps checks for 14 days (`checks_timeout_seconds` = 1209600),
-- which at that pace is the last two checks of each station - 108,379 of them on 2026-11-28. The
-- daily update fetches all of them and the table accumulates, so the history begins with the
-- first load and reaches back about two weeks before it.
--
-- The station table's `lastcheckok`, `codec` and `bitrate` are the latest of these; this table is
-- the history behind them, plus what only a check records: how long the connection took, the
-- sampling rate, the streaming server's software, and the metadata the stream announced about
-- itself in its own headers (`name`, `description`, `tags`, `homepage` and the rest, NULL when the
-- stream sent none). A literal '(null)' in those columns is what the stream itself sent.
--
--     -- Which streaming servers the directory runs on.
--     SELECT splitByChar(' ', ifNull(server_software, ''))[1] AS software, count()
--     FROM datasets.radio_browser_checks FINAL GROUP BY software ORDER BY count() DESC LIMIT 20
ATTACH TABLE datasets.radio_browser_checks UUID 'c504a43d-7f2c-55c6-bc14-c9975148cb08'
(
    stationuuid UUID,
    check_time DateTime('UTC'),
    checkuuid UUID,
    source LowCardinality(String),              -- the checker that ran it (a worker pod's name)
    ok UInt8,                                   -- 1 if the stream played
    codec LowCardinality(String),
    bitrate UInt32,                             -- kbit/s
    hls UInt8,
    sampling Nullable(UInt32),                  -- Hz, as the stream reported it
    timing_ms UInt32,                           -- how long the check took
    ssl_error UInt8,
    urlcache String,                            -- the stream URL the check ended up at
    server_software Nullable(String),
    -- The stream's own metadata, from its headers.
    metainfo_overrides_database UInt8,          -- 1 if the stream asks for its headers to override the directory
    public Nullable(UInt8),
    name Nullable(String),
    description Nullable(String),
    tags Nullable(String),
    countrycode Nullable(String),
    countrysubdivisioncode Nullable(String),
    languagecodes Nullable(String),
    homepage Nullable(String),
    favicon Nullable(String),
    loadbalancer Nullable(String),
    do_not_index Nullable(String),
    geo_lat Nullable(Float64),
    geo_long Nullable(Float64)
)
-- Replacing on the whole key, of which checkuuid is the unique part: each day's fetch is the whole
-- fourteen-day window again. Count with FINAL.
ENGINE = ReplacingMergeTree
ORDER BY (stationuuid, check_time, checkuuid)
SETTINGS disk = 'datasets', refresh_parts_interval = 1800;
