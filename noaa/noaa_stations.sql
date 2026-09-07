-- GHCN-D station list: id, coordinates, elevation, state, name, GSN/HCN flags, WMO id.
ATTACH TABLE datasets.noaa_stations UUID '2e0f1b00-e909-58c3-a69e-4db951324cd3'
(
    id String,
    lat Float64,
    lon Float64,
    elevation Float32,
    state LowCardinality(String),
    name String,
    gsn_flag LowCardinality(String),
    hcn_crn_flag LowCardinality(String),
    wmo_id String,
    location Point MATERIALIZED (lon, lat)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 3600;
