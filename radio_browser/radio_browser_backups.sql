-- Radio Browser's own daily backups of its station list, from https://backups.radio-browser.info/:
-- one file a day since 2026-08-11, about 54,000 stations each, eleven columns.
--
-- This is the only history of the directory older than the day this collection started taking its
-- own snapshots (radio_browser_stations). It is a thin one - name, stream URL, homepage, favicon,
-- tags, country, subdivision, languages and coordinates, and nothing about votes, clicks, codecs or
-- checks - but it does show stations being added, renamed, re-tagged and deleted, day by day.
--
-- The site keeps 90 files and deletes the oldest each day, so the daily update loads each new file
-- as it appears and the table accumulates; what had already rotated away before the first load
-- (everything before 2026-08-11 at the time of writing) is gone and was never ours to load.
--
--     -- The size of the directory, day by day.
--     SELECT toDate(backup_time) AS day, count() AS stations
--     FROM datasets.radio_browser_backups GROUP BY day ORDER BY day
--
-- The columns are named as in radio_browser_stations where they hold the same thing, rather than as
-- the backup files name them: `url_stream` is `url`, `url_homepage` is `homepage`, `url_favicon`
-- is `favicon`, `iso_3166_1` is `countrycode` and `iso_639` is `languagecodes`.
ATTACH TABLE datasets.radio_browser_backups UUID '92cd37d0-6bfc-5bb8-a62b-91e6d4bc36f8'
(
    -- From the file name, radiobrowser_stations_YYYYMMDD_HHMMSS.json.gz. The time of day drifts -
    -- 06:41 in August, 22:37 in November - so compare days with toDate(backup_time).
    backup_time DateTime('UTC'),
    stationuuid UUID,
    name String,
    url String,
    homepage String,
    favicon String,
    tags Array(String),
    countrycode LowCardinality(String),
    iso_3166_2 LowCardinality(String),
    languagecodes Array(String),
    geo_lat Nullable(Float64),
    geo_long Nullable(Float64)
)
-- ReplacingMergeTree so that a file loaded twice collapses to one copy; the loader also skips a
-- file whose backup_time is already present.
ENGINE = ReplacingMergeTree
-- Station first, for compression: see radio_browser_stations.sql, where this was measured on
-- these files.
ORDER BY (stationuuid, backup_time)
SETTINGS disk = 'datasets', refresh_parts_interval = 1800;
