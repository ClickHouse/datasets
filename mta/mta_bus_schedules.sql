-- MTA bus timetables since 2021: every scheduled stop of every trip for each schedule date, NYCT and MTA Bus (data.ny.gov, one dataset per year).
ATTACH TABLE datasets.mta_bus_schedules UUID '9be5e34e-147f-58ce-8911-410dd8f4249d'
(
    schedule_date Date,
    day_type LowCardinality(String),
    borough LowCardinality(String),
    operator LowCardinality(String) COMMENT 'NYCT or MTABC',
    service_id LowCardinality(String),
    direction LowCardinality(String),
    shape_id LowCardinality(String),
    trip_type LowCardinality(String),
    route_id LowCardinality(String),
    stop_sequence UInt16,
    stop_id LowCardinality(String),
    stop_name LowCardinality(String),
    schedule_time DateTime('America/New_York'),
    origin LowCardinality(String),
    destination LowCardinality(String),
    school LowCardinality(String),
    revenue_stop LowCardinality(String),
    timepoint LowCardinality(String),
    boarding LowCardinality(String),
    alighting LowCardinality(String),
    distance_from_start Float64 COMMENT 'Feet along the shape',
    trip_headsign LowCardinality(String),
    block_id String,
    depot_code LowCardinality(String),
    bundle LowCardinality(String) COMMENT 'Schedule pick, e.g. 2025Aug'
)
ENGINE = MergeTree
ORDER BY (schedule_date, route_id, shape_id, schedule_time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
