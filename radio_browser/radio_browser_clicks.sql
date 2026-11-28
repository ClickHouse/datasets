-- Every click recorded by Radio Browser: one row each time a player app reported that a listener
-- started a station, about 250,000 a day.
--
-- Apps are asked to call /json/url/<stationuuid> whenever a user starts a stream, and that call is
-- the click. The server keeps clicks for 24 hours (`clicks_timeout_seconds` = 86400 in its
-- /json/config) and then deletes them, which is why there is no backfill: this table begins on the
-- day its collector started, and the collector runs every six hours so that a missed run or two
-- loses nothing. A click carries no listener identity - no IP, no app - only which station and when.
--
-- These are the clicks that the stations' `clickcount` counts: on 2026-11-28 the 24 hours of
-- clicks listed numbered 250,457 and the stations' clickcounts, fetched a few minutes earlier,
-- summed to 247,252. The server also has a `click_valid_timeout_seconds` of a day, which by its
-- name limits how often one client's click on one station is counted; the API does not document
-- it further.
--
--     -- Listening by hour of the day (UTC), all stations.
--     SELECT toHour(click_time) AS h, count() FROM datasets.radio_browser_clicks GROUP BY h ORDER BY h
ATTACH TABLE datasets.radio_browser_clicks UUID '974368fe-4b72-543c-a73a-d0c36402bd4f'
(
    stationuuid UUID,
    click_time DateTime('UTC'),
    clickuuid UUID                              -- the click's own id, and what makes a re-fetch idempotent
)
-- Replacing on the whole key, of which clickuuid is the unique part: every run overlaps the last
-- by design. Count with FINAL.
ENGINE = ReplacingMergeTree
ORDER BY (stationuuid, click_time, clickuuid)
SETTINGS disk = 'datasets', refresh_parts_interval = 1800;
