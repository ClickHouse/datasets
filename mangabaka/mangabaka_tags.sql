-- MangaBaka's tag vocabulary: one row per tag applied to at least one series, with its place in
-- the tag tree. Built from the tags_v2 entries of mangabaka_series, where these fields repeat
-- unchanged on every series a tag is on. CC BY-NC-SA 4.0: see LICENSE-mangabaka.txt.
ATTACH TABLE datasets.mangabaka_tags UUID '0eeba4fd-b9a5-5085-8e9f-ddb446868f97'
(
    id UInt32,
    name String,
    name_path String COMMENT 'The path from the root of the tree: Activities > Physical Activities > Swordplay',
    level UInt8,
    parent_id Nullable(UInt32),
    is_genre Bool,
    content_rating LowCardinality(String),
    series_count UInt32 COMMENT 'How many series MangaBaka counts the tag on, as of the dump',
    description Nullable(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
