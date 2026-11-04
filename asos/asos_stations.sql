-- The airfields behind asos_observations: where they are and who runs them.
--
-- One row per station identifier. The position and metadata ride along on every observation in
-- the source files, which is how this table is built - by reducing those repeated values - so
-- a station that moved or was re-sited shows its most recent position here.
--
-- NOT ONLY THE UNITED STATES, despite the network's name. The archive carries 14 countries,
-- largely because the Iowa Mesonet also ingests the military and territorial fields the US
-- reports for.
ATTACH TABLE datasets.asos_stations UUID '9598be44-d723-5af9-a664-df23ed92d4a4'
(
    station LowCardinality(String),
    name String COMMENT 'The field as the network names it',
    state LowCardinality(String) COMMENT 'Two-letter state or territory; empty outside the US',
    country LowCardinality(String),
    county LowCardinality(String),
    wfo LowCardinality(String) COMMENT 'The NWS forecast office responsible for it',
    tzname LowCardinality(String) COMMENT 'IANA timezone of the field',
    latitude Float64,
    longitude Float64,
    elevation Nullable(Float32) COMMENT 'Metres above sea level',
    observations UInt64 COMMENT 'Rows this station contributed to asos_observations',
    first_seen DateTime64(0),
    last_seen DateTime64(0),
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((longitude + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * ((1 / 2) - ((log(tan(((least(greatest(latitude, -85.0511), 85.0511) + 90) / 360) * pi())) / pi()) / 2))
)
ENGINE = MergeTree
ORDER BY station
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
