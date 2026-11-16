ATTACH TABLE datasets.stackoverflow_comments UUID '65cc3072-7ed6-5008-bca8-629dd6f4561e'
(
    Id UInt32,
    PostId UInt32,
    Score UInt16,
    Text String,
    CreationDate DateTime64(3, 'UTC'),
    UserId Int32,
    UserDisplayName LowCardinality(String),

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
ORDER BY CreationDate
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
