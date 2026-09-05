-- GBIF species occurrences: 2.8 billion georeferenced observations and specimens of all kingdoms of life (CC0 and CC-BY records only).
ATTACH TABLE datasets.gbif_occurrences UUID '338bd251-7754-5b74-9221-640fbaad5f22'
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
