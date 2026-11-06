-- One row per car per race, from the 1950 British Grand Prix on. The finishing order, the grid
-- it started from, who was driving, what engine was in the back, and why it stopped if it did.
--
-- From f1db, a community project that rebuilds the whole history on every release. See the
-- dataset README for what is and is not in it.
ATTACH TABLE datasets.f1db_race_results UUID 'd07eca17-ab00-5673-9432-2e4327952c41'
(
    race_id UInt16,
    year UInt16,
    round UInt8,
    position_display_order UInt8,
    position_number Nullable(UInt8),
    position_text LowCardinality(String),
    driver_number UInt8,
    driver_id String,
    constructor_id LowCardinality(String),
    engine_manufacturer_id LowCardinality(String),
    tyre_manufacturer_id LowCardinality(String),
    shared_car Bool,
    laps Nullable(UInt8),
    time Nullable(String),
    time_millis Nullable(UInt32),
    time_penalty Nullable(String),
    time_penalty_millis Nullable(UInt16),
    gap Nullable(String),
    gap_millis Nullable(UInt32),
    gap_laps Nullable(UInt8),
    interval Nullable(String),
    interval_millis Nullable(UInt32),
    reason_retired LowCardinality(Nullable(String)),
    points Nullable(Float64),
    pole_position Bool,
    qualification_position_number Nullable(UInt8),
    qualification_position_text LowCardinality(Nullable(String)),
    grid_position_number Nullable(UInt8),
    grid_position_text LowCardinality(Nullable(String)),
    positions_gained Nullable(Int32),
    pit_stops Nullable(UInt8),
    fastest_lap Nullable(Bool),
    driver_of_the_day Nullable(Bool),
    grand_slam Bool
)
ENGINE = MergeTree
ORDER BY (year, round, position_display_order)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
