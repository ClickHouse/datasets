-- Every recorded pit stop. Only from 2011 for most races: before that nobody published them.
--
-- From f1db, a community project that rebuilds the whole history on every release. See the
-- dataset README for what is and is not in it.
ATTACH TABLE datasets.f1db_pit_stops UUID '498f524c-87cd-50b6-afab-985f7331da44'
(
    race_id UInt16,
    year UInt16,
    round UInt8,
    position_display_order UInt8,
    position_number UInt8,
    position_text UInt8,
    driver_number UInt8,
    driver_id LowCardinality(String),
    constructor_id LowCardinality(String),
    engine_manufacturer_id LowCardinality(String),
    tyre_manufacturer_id LowCardinality(String),
    stop UInt8,
    lap UInt8,
    time Nullable(String),
    time_millis Nullable(UInt32)
)
ENGINE = MergeTree
ORDER BY (year, round, driver_id, stop)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
