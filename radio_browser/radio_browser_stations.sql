-- Every station in Radio Browser, once a day: about 54,000 rows per snapshot_date.
--
-- The API serves only the present - one row per station, overwritten as votes arrive, checks run
-- and clicks are counted. Taking the whole list every day and keeping every day is what turns
-- `votes`, `clickcount`, `lastcheckok` and `bitrate` into time series, and it is the only way they
-- become one: the site's own daily backups (radio_browser_backups) carry none of those columns.
--
--     -- The stations that gained the most votes over the last week.
--     SELECT name, countrycode, max(votes) - min(votes) AS gained
--     FROM datasets.radio_browser_stations
--     WHERE snapshot_date >= today() - 7
--     GROUP BY stationuuid, name, countrycode ORDER BY gained DESC LIMIT 20
--
-- Taken from /json/stations?hidebroken=false, so stations whose last check failed are included
-- (`lastcheckok = 0`, about 1% of them); the site hides those from its own listings by default.
--
-- Columns are as the API serves them, with four changes: the comma-separated `tags`, `language`
-- and `languagecodes` are split into arrays; the timestamps are parsed (the API gives each twice,
-- as "YYYY-MM-DD HH:MM:SS" in UTC and as ISO 8601, and only one copy is kept); an empty timestamp
-- is NULL; and `geo_distance` is left out, because it is only filled in by a search around a point
-- and is NULL in every row of the full list. `serveruuid` is NULL in every row too, as of
-- 2026-11-28, and is kept because the API documents it.
ATTACH TABLE datasets.radio_browser_stations UUID '81527082-acd5-5330-99bd-31b7afd8414c'
(
    snapshot_date Date,                         -- the UTC day the list was fetched
    snapshot_time DateTime('UTC'),              -- when the fetch started
    stationuuid UUID,                           -- the station's permanent id
    changeuuid UUID,                            -- the id of the station's latest edit; see radio_browser_changes
    serveruuid Nullable(UUID),
    name String,
    url String,                                 -- the stream URL as submitted (may be a playlist)
    url_resolved String,                        -- the stream URL the checker ended up at
    homepage String,
    favicon String,
    tags Array(String),
    country LowCardinality(String),
    countrycode LowCardinality(String),         -- ISO 3166-1 alpha-2
    iso_3166_2 LowCardinality(String),          -- subdivision, e.g. 'DE-BY'; mostly empty
    state String,                               -- free text, as the submitter wrote it
    language Array(String),                     -- free text names, lower case
    languagecodes Array(String),                -- ISO 639 codes
    votes UInt32,                               -- cumulative, one per IP per station per ten minutes
    lastchangetime DateTime('UTC'),             -- the station's latest edit
    codec LowCardinality(String),               -- as the last check detected it
    bitrate UInt32,                             -- kbit/s, as the last check detected it; 0 when unknown
    hls UInt8,                                  -- 1 if the stream is HLS
    lastcheckok UInt8,                          -- 1 if the latest check reached a playable stream
    lastchecktime Nullable(DateTime('UTC')),
    lastcheckoktime Nullable(DateTime('UTC')),  -- the last time a check succeeded; NULL if never
    lastlocalchecktime Nullable(DateTime('UTC')),
    clicktimestamp Nullable(DateTime('UTC')),   -- the latest click; NULL if none within the retention window
    -- Clicks in the last 24 hours, not cumulative: the server forgets clicks after a day. Summing
    -- this column across snapshots is how to get a long-run listen count. radio_browser_clicks
    -- has the individual clicks.
    clickcount UInt32,
    clicktrend Int32,                           -- clicks in the last 24 hours minus the 24 before
    ssl_error UInt8,                            -- 1 if the stream's TLS certificate failed to verify
    geo_lat Nullable(Float64),
    geo_long Nullable(Float64),
    has_extended_info UInt8                     -- 1 if the stream serves the stream-check extended metadata
)
-- ReplacingMergeTree so that one day loaded twice collapses to one; the loader also refuses to load
-- a day that is already present, so in practice there are no duplicates to collapse.
ENGINE = ReplacingMergeTree
-- Station first, not day first. A station changes little from one day to the next, so with its
-- days side by side the names, URLs and tags compress to almost nothing after the first: measured
-- on four days of the backups, the same rows took 11.3 MiB ordered (stationuuid, day) against
-- 33.5 MiB ordered (day, stationuuid), and the gap widens with every day added. The price is that
-- "the latest snapshot" reads the whole table rather than one day of it - about twenty million
-- rows a year of a few columns, which is fast.
ORDER BY (stationuuid, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 1800;
