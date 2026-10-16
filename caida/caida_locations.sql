-- The GeoNames places the facility and exchange records point at, carried alongside them so the
-- coordinates in this dataset resolve without a second source.
ATTACH TABLE datasets.caida_locations UUID '21bf49f0-817d-5a27-8ec9-093e18553715'
(
    geo_id Int64,
    snapshot Date,
    name String,
    asciiname String,
    country_code LowCardinality(String),
    latitude Float64,
    longitude Float64,
    population Int64,
    feature_class LowCardinality(String),
    feature_code LowCardinality(String),
    alternatenames Array(String)
)
ENGINE = MergeTree
ORDER BY (geo_id, snapshot)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
