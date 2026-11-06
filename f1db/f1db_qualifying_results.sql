-- One row per car per qualifying session. `position_text` carries the non-positions - DNQ, DNS,
-- EX - that a number cannot.
--
-- From f1db, a community project that rebuilds the whole history on every release. See the
-- dataset README for what is and is not in it.
ATTACH TABLE datasets.f1db_qualifying_results UUID '901cf1ae-a7c3-52c1-b561-2382c53e1ba9'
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
    time Nullable(String),
    time_millis Nullable(UInt32),
    q1 Nullable(String),
    q1_millis Nullable(UInt32),
    q2 Nullable(String),
    q2_millis Nullable(UInt32),
    q3 Nullable(String),
    q3_millis Nullable(UInt32),
    gap Nullable(String),
    gap_millis Nullable(Int32),
    interval Nullable(String),
    interval_millis Nullable(Int32),
    laps Nullable(UInt8)
)
ENGINE = MergeTree
ORDER BY (year, round, position_display_order)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
