-- Random 10% sample of gbif_occurrences.
ATTACH TABLE datasets.gbif_occurrences_sample10 UUID '67917c09-4e29-5c5d-84a8-f2c3c5e32dd4'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    lat Float64,
    lon Float64,
    eventdate Date,
    year UInt16,
    kingdom LowCardinality(String),
    phylum LowCardinality(String),
    class LowCardinality(String),
    `order` LowCardinality(String),
    family LowCardinality(String),
    genus String,
    species String,
    scientificname String,
    taxonrank LowCardinality(String),
    basisofrecord LowCardinality(String),
    countrycode LowCardinality(String),
    individualcount UInt32,
    recordedby String,
    license LowCardinality(String)
)
ENGINE = MergeTree
PARTITION BY intDiv(mercator_x, 536870912)
ORDER BY (mortonEncode(mercator_x, mercator_y), eventdate)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
