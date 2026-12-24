-- The 166 groups of the Open Gauquelin Database: published samples (type history) and occupations.
-- opengauquelin.org, CC BY-SA 4.0.
ATTACH TABLE datasets.gauquelin_groups UUID '3648b11b-1fc6-51b6-93aa-75caa70e30a3'
(
    slug String,
    name String,
    type LowCardinality(String) COMMENT 'history: a published sample; occupation',
    persons UInt32 COMMENT 'Members, sub-occupations included',
    wikidata_id String,
    description String,
    sources Array(String) COMMENT 'gauquelin_sources.slug',
    parents Array(String),
    children Array(String)
)
ENGINE = MergeTree
ORDER BY slug
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
