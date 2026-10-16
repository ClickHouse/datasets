-- Colocation facilities: the actual buildings the internet is interconnected in, with coordinates.
-- geo_id joins to caida_locations.
ATTACH TABLE datasets.caida_facilities UUID 'b9e66afd-c6cd-55b1-86de-58f2006276bf'
(
    fac_id UInt32,
    snapshot Date,
    name String,
    city String,
    country LowCardinality(String),
    region LowCardinality(String),
    latitude Float64,
    longitude Float64,
    geo_id Int64,                               -- GeoNames id; joins to caida_locations
    sources Array(String)
)
ENGINE = MergeTree
ORDER BY (fac_id, snapshot)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
