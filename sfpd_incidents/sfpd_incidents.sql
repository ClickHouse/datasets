-- Police incident reports of the City and County of San Francisco, 2003 to now. Two datasets stitched
-- together: the historical one that ends in May 2018 and the current one that starts there.
ATTACH TABLE datasets.sfpd_incidents UUID 'afd8966e-2581-5f57-98fa-2bf660403749'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    time DateTime,
    incident_id String,
    incident_number String,
    incident_code LowCardinality(String),
    category LowCardinality(String),
    subcategory LowCardinality(String),
    description LowCardinality(String),
    resolution LowCardinality(String),
    police_district LowCardinality(String),
    neighborhood LowCardinality(String),
    address String,
    lat Float64,
    lon Float64,
    era LowCardinality(String)   -- 'historical' up to May 2018, 'current' after it
)
ENGINE = MergeTree
ORDER BY (time, incident_id)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 3600;
