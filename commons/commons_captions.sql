-- The multilingual captions people have written for Commons files: about 11 million of them,
-- over 150 million files.
--
-- A caption is the one-line "what is this" that the upload form asks for, stored as the label
-- of the file's mediainfo entity. It is not the file description page, which is wikitext and
-- is not in this dataset, and it is not the file name.
--
-- The coverage is the story: fewer than one file in ten has a caption in any language at all.
-- Structured data arrived on Commons in 2019 and the backlog is fifteen years deep.
ATTACH TABLE datasets.commons_captions UUID '9578bdfb-14b2-56d1-9559-2ebdb3b0eced'
(
    page_id UInt64,
    language LowCardinality(String),
    caption String,

    -- Full-text search over `caption`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(caption, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX caption_text(caption) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(caption)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (page_id, language)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
