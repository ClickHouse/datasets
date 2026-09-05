-- iNaturalist observations: hundreds of millions of georeferenced wildlife sightings with photos, from the iNaturalist Open Data export.
ATTACH TABLE datasets.inaturalist_observations UUID '557a23ac-eaa3-5436-8f1d-9d39389eb21b'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    observation_uuid UUID,
    lat Float64,
    lon Float64,
    positional_accuracy UInt32,
    observed_on Date,
    taxon_id UInt32,
    name String,
    rank LowCardinality(String),
    quality_grade LowCardinality(String),
    observer_id UInt32
)
ENGINE = MergeTree
PARTITION BY intDiv(mercator_x, 536870912)
ORDER BY (mortonEncode(mercator_x, mercator_y), observed_on)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
