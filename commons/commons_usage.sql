-- Which page on which wiki uses each Commons file: 601 million rows, and the answer to "what
-- is this picture actually for".
--
-- Commons exists to be used by the other projects, and this is the only place that measures it.
-- A file with no rows here is in nobody's article; a file with ten thousand is in a template or
-- a navigation box. The most-used files on Commons are not photographs at all - they are the
-- icons and flags that appear in the furniture of every page.
--
-- Self-contained: `file` is the Commons file name and `wiki`, `namespace` and `title` describe
-- the page using it, with no join needed. `file` joins to `commons_files.name`.
ATTACH TABLE datasets.commons_usage UUID 'f0c520f3-c3e8-5331-9d69-973c4b67870f'
(
    file String COMMENT 'The Commons file name, underscored - joins to commons_files.name',
    wiki LowCardinality(String) COMMENT 'enwiki, dewiki, wikidatawiki, ...',
    namespace Int32 COMMENT 'The namespace of the using page on that wiki',
    title String COMMENT 'The using page title, underscored',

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
ORDER BY (file, wiki, title)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
