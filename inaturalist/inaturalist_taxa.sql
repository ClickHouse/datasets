-- iNaturalist taxonomy: id, scientific name and rank of every taxon.
ATTACH TABLE datasets.inaturalist_taxa UUID '3ff2d02c-9326-5722-99a8-64b6c3f386fd'
(
    taxon_id UInt64,
    name String,
    rank LowCardinality(String),
    -- Float32, and it used to be Int32. iNaturalist's rank levels are a ladder with halves on
    -- it: zoosubsection is 33.5 and parvorder 34.5, wedged between the integer ranks they sit
    -- between. Reading the column as an integer fails on the first one - "Cannot parse input:
    -- expected '\t' before: '.5\tzoosubsection'" - which is at least loud.
    --
    -- **0 means iNaturalist has not placed the rank on its ladder**, not that the rank is the
    -- lowest: the column is empty in the source for supersect and its like.
    rank_level Float32,
    ancestry String,
    active Bool
)
ENGINE = MergeTree
ORDER BY taxon_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
