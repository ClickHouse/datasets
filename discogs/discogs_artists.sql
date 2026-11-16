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
    members Array(Tuple(id UInt32, name String)),

    -- Full-text search over `name`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(name, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX name_text(name) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(name)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
