-- Discogs artists: people, groups and the aliases they record under. Discogs is a collector's
-- database, so its strength is the connections - who is whose alias, who was in which group.
ATTACH TABLE datasets.discogs_artists UUID '2cddb2cb-670b-57de-a128-59adebae4f68'
(
    id UInt32,
    name String,
    realname String,
    profile String,
    data_quality LowCardinality(String),      -- the editors' own confidence in the entry
    urls Array(String),
    namevariations Array(String),             -- spellings seen on sleeves
    aliases Array(Tuple(id UInt32, name String)),
    groups Array(Tuple(id UInt32, name String)),
    members Array(Tuple(id UInt32, name String))
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 86400;
