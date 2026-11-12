-- Random 10% sample of birds, for interactive maps.
ATTACH TABLE datasets.birds_sample10 UUID '5beea413-54d6-5750-8232-20855756b264'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    lat Float32,
    lon Float32,
    date Date,
    -- A String, as in birds. GBIF's taxon keys became alphanumeric between the 2023 backbone
    -- and the 2026 occurrence snapshots; the sample is a copy of the table and has to agree
    -- with it, or the SELECT * that fills it fails on the first key with a letter in it.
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
