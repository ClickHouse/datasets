-- 1.5 billion bird observations of the eBird Observation Dataset, as published through GBIF.
ATTACH TABLE datasets.birds UUID 'e1b65e5c-de4a-5a65-9abd-85ad0ceb1020'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    lat Float32,
    lon Float32,
    date Date,
    -- A String, and it used to be a UInt32. GBIF replaced the numeric backbone keys with
    -- alphanumeric ones ('MMYJ' is the American bittern, '3W7DR' the colasisi) somewhere
    -- between the 2023 backbone release and the 2026 occurrence snapshots, and the old loader
    -- failed on the first one it met: "Cannot parse string 'PDPP' as UInt32".
    taxonkey String,
    `order` LowCardinality(String),
    family LowCardinality(String),
    genus LowCardinality(String),
    species LowCardinality(String),
    scientificname LowCardinality(String),
    vernacularname LowCardinality(String),
    countrycode LowCardinality(String),
    stateprovince LowCardinality(String),
    locality String,
    individualcount UInt32,
    recordedby String,
    basisofrecord LowCardinality(String),
    institutioncode LowCardinality(String),
    collectioncode LowCardinality(String),
    catalognumber String,
    occurrenceid String
)
ENGINE = MergeTree
ORDER BY (mortonEncode(mercator_x, mercator_y), date)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
