-- LIRR and Metro-North stations with branch, fare zone, accessibility and coordinates (data.ny.gov wxmd-5cpm).
ATTACH TABLE datasets.mta_rail_stations UUID 'd9ad1655-45fa-5067-b047-1f6852412d3a'
(
    railroad LowCardinality(String),
    code String,
    station_name String,
    branch LowCardinality(String),
    latitude Float64,
    longitude Float64,
    outbound_title String,
    inbound_title String,
    zone LowCardinality(String),
    station_url String,
    parking_map_url String,
    accessibility LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (railroad, code)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
