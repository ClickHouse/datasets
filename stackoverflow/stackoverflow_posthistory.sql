ATTACH TABLE datasets.stackoverflow_posthistory UUID '43a48264-1647-5482-9025-b6b6f78ff916'
(
    Id UInt64,
    PostHistoryTypeId UInt8,
    PostId Int32,
    RevisionGUID String,
    CreationDate DateTime64(3, 'UTC'),
    UserId Int32,
    Text String,
    ContentLicense LowCardinality(String),
    Comment String,
    UserDisplayName String,

    -- Full-text search over `Text`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(Text, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX text_text(Text) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(Text)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (CreationDate, PostId)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
