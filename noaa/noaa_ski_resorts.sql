-- US ski resorts: elevation, size, difficulty of the runs and coordinates, one row per resort. To be
-- joined with the weather stations nearby.
ATTACH TABLE datasets.noaa_ski_resorts UUID 'd3f01433-d226-53c8-b9eb-4431f68649da'
(
    resort_name String COMMENT 'Name and state code, such as "Alta, UT"',
    state LowCardinality(String),
    summit Nullable(UInt16) COMMENT 'Elevation of the summit (feet)',
    base Nullable(UInt16) COMMENT 'Elevation of the base (feet)',
    vertical Nullable(UInt16) COMMENT 'Vertical drop (feet)',
    lifts Nullable(UInt16),
    runs Nullable(UInt16),
    acres Nullable(UInt16) COMMENT 'Skiable area (acres)',
    green_percent Nullable(Float64) COMMENT 'Easy runs, as a fraction of 1',
    green_acres Nullable(Float64),
    blue_percent Nullable(Float64) COMMENT 'Intermediate runs, as a fraction of 1',
    blue_acres Nullable(Float64),
    black_percent Nullable(Float64) COMMENT 'Difficult runs, as a fraction of 1',
    black_acres Nullable(Float64),
    lat Nullable(Float64) COMMENT 'NULL where the source places the resort outside its state',
    lon Nullable(Float64) COMMENT 'NULL where the source places the resort outside its state'
)
ENGINE = MergeTree
ORDER BY resort_name
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
