-- Every world-championship race since 1950: where, when, how long, and which
-- championship it decided.
--
-- From f1db, a community project that rebuilds the whole history on every release. See the
-- dataset README for what is and is not in it.
ATTACH TABLE datasets.f1db_races UUID '3872de3d-3b92-5fc9-a071-92e10d0efa9b'
(
    id UInt16,
    year UInt16,
    round UInt8,
    date Date,
    grand_prix_id LowCardinality(String),
    official_name String,
    qualifying_format LowCardinality(String),
    sprint_qualifying_format Nullable(String),
    circuit_id LowCardinality(String),
    circuit_layout_id LowCardinality(String),
    circuit_type LowCardinality(String),
    direction LowCardinality(String),
    course_length Float64,
    turns UInt8,
    laps UInt8,
    distance Float64,
    scheduled_laps Nullable(UInt8),
    scheduled_distance Nullable(Float64),
    drivers_championship_decider Bool,
    constructors_championship_decider Bool,
    qualifying_date Nullable(Date),
    sprint_race_date Nullable(Date),
    sprint_race_laps Nullable(UInt8),
    sprint_race_distance Nullable(Float64),
    sprint_race_scheduled_laps Nullable(UInt8),
    sprint_race_scheduled_distance Nullable(Float64)
)
ENGINE = MergeTree
ORDER BY (year, round)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
