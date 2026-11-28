-- The stations, from https://music.abcradio.net.au/api/v1/services.json: ten rows, reloaded on
-- every run. `service_id` is what abc_radio_plays.station holds.
--
-- The list is the API's current one, not a history. ABC Dig Music (`dig`) is still in it: it
-- became Double J at the end of April 2014, so its plays are only the first few days of the log
-- (216 on 2014-04-27). If a station ever leaves the list, the ReplacingMergeTree keeps its last
-- row rather than losing the name.
ATTACH TABLE datasets.abc_radio_stations UUID '539cf7a3-1ec1-5daa-96e4-37e683afcd96'
(
    service_id LowCardinality(String),
    station_id String COMMENT 'ABC''s identifier for the service (its `arid`)',
    name String,
    description String,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY service_id
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
