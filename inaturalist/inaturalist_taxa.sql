-- iNaturalist taxonomy: id, scientific name and rank of every taxon.
ATTACH TABLE datasets.inaturalist_taxa UUID '3ff2d02c-9326-5722-99a8-64b6c3f386fd'
(
    taxon_id UInt64,
    name String,
    rank LowCardinality(String),
    rank_level Int32,
    ancestry String,
    active Bool
)
ENGINE = MergeTree
ORDER BY taxon_id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 21600;
