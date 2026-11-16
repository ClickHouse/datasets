-- Every Hacker News item (stories, comments, polls, jobs) in its latest observed version.
-- ReplacingMergeTree: query with FINAL (or accept a few duplicates) to get one row per id.
-- root_id is the story (or poll/job) at the top of the thread an item belongs to, resolved at insert time through
-- the hierarchical dictionary hackernews_parents (parent -> ... -> root); a story is its own root. If the parent is not in
-- the dictionary yet (it refreshes every minute), root_id falls back to the parent.
ATTACH TABLE datasets.hackernews UUID '44869355-545b-5c8a-9720-e2c32476673b'
(
    update_time DateTime DEFAULT now(),
    id UInt32,
    deleted UInt8,
    type Enum8('story' = 1, 'comment' = 2, 'poll' = 3, 'pollopt' = 4, 'job' = 5),
    by LowCardinality(String),
    time DateTime,
    text String,
    dead UInt8,
    parent UInt32,
    poll UInt32,
    kids Array(UInt32),
    url String,
    score Int32,
    title String,
    parts Array(UInt32),
    descendants Int32,
    root_id UInt32 DEFAULT if(parent = 0, id, arrayConcat([toUInt64(parent)], dictGetHierarchy('datasets.hackernews_parents', parent))[-1]),

    -- Full-text search over `text` and `title`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(text, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX text_text(text) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(text)) GRANULARITY 1,
    INDEX title_text(title) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(title)) GRANULARITY 1
)
ENGINE = ReplacingMergeTree(update_time)
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
