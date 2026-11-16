-- The tracklists, one row per track. Ten times the rows of the releases they belong to, which is why
-- they are their own table rather than a nested column.
ATTACH TABLE datasets.discogs_tracks UUID 'fff526ce-df6d-5796-ba54-b6a16ef6e46c'
(
    release_id UInt32,
    sequence UInt16,                          -- position in the tracklist, from 1
    position String,                          -- as printed: 'A1', '2-04', '' for an untitled index
    title String,
    duration String,                          -- as entered: '3:45', often empty
    duration_seconds UInt32,                  -- 0 where there is no usable duration
    artists Array(Tuple(id UInt32, name String, anv String, join_phrase String, role String)),

    -- Full-text search over `title`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(title, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX title_text(title) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(title)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (release_id, sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
