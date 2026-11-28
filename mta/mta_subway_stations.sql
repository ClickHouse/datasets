-- MTA subway stations: one row per station of the GTFS feed, with complex, lines, routes, structure, ADA accessibility and coordinates (data.ny.gov 39hk-dx4f).
ATTACH TABLE datasets.mta_subway_stations UUID '39816f70-d57e-53d4-a7a7-6a774be2af07'
(
    gtfs_stop_id String,
    station_id UInt16,
    complex_id UInt16 COMMENT 'Joins the station_complex_id of the ridership tables',
    division LowCardinality(String),
    line LowCardinality(String),
    stop_name String,
    borough LowCardinality(String) COMMENT 'Bx, B, M, Q or SI',
    cbd Bool COMMENT 'Inside the Central Business District',
    daytime_routes String COMMENT 'Space-separated',
    structure LowCardinality(String),
    gtfs_latitude Float64,
    gtfs_longitude Float64,
    north_direction_label String,
    south_direction_label String,
    ada UInt8 COMMENT '0 not accessible, 1 accessible, 2 partially',
    ada_northbound UInt8,
    ada_southbound UInt8,
    ada_notes String
)
ENGINE = MergeTree
ORDER BY (gtfs_stop_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
