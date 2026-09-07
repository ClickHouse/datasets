-- Common names of every taxon in the GBIF backbone, in every language it has one.
-- birds.vernacularname is the English name from here, resolved when the observations are loaded.
ATTACH TABLE datasets.birds_vernacular_names UUID '4e622b8a-4849-5dd9-9c74-c4bf683726c1'
(
    taxonkey UInt32,
    language LowCardinality(String),
    name String,
    countrycode LowCardinality(String),
    source String
)
ENGINE = MergeTree
ORDER BY (taxonkey, language, name)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 86400;
