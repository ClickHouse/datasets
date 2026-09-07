-- The USGS/ANSS global earthquake catalog: every located seismic event, from the FDSN event service.
-- ReplacingMergeTree because the catalog is revised: magnitudes are recomputed and locations refined
-- for days or weeks after an event, and `updated` is the version that decides which row wins.
ATTACH TABLE datasets.usgs_earthquakes UUID '88b63242-72fb-558c-8211-d3f227f3a96e'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((longitude + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(latitude, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    INDEX idx_mag (mag) TYPE minmax,
    time DateTime64(3),
    latitude Float64,
    longitude Float64,
    depth Float32,
    mag Float32,
    magType LowCardinality(String),
    nst UInt16,
    gap Float32,
    dmin Float32,
    rms Float32,
    net LowCardinality(String),
    id String,
    updated DateTime64(3),
    place String,
    type LowCardinality(String),
    horizontalError Float32,
    depthError Float32,
    magError Float32,
    magNst UInt16,
    status LowCardinality(String),
    locationSource LowCardinality(String),
    magSource LowCardinality(String)
)
ENGINE = ReplacingMergeTree(updated)
ORDER BY (time, id)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 300;
