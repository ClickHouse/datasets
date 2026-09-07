-- Animal tracking: one location fix from a tag on an animal, from the published data packages of the
-- Movebank Data Repository. Where eBird records that somebody saw a bird, this records where one
-- individual animal actually went, minute by minute, for as long as its tag kept reporting.
ATTACH TABLE datasets.movebank_events UUID '3d548a17-85d6-5f3e-86b7-2bec36af1056'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    study_id LowCardinality(String),
    study_name LowCardinality(String),
    taxon LowCardinality(String),
    individual String,
    tag String,
    sensor LowCardinality(String),
    time DateTime64(3),
    lon Float64,
    lat Float64,
    event_id UInt64
)
ENGINE = MergeTree
ORDER BY (study_id, individual, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 86400;
