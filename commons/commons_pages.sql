-- Every page on Commons, of every kind: 191 million rows, of which 150 million are files and
-- most of the rest are categories.
--
-- This is the hub. `page_id` is what `commons_files`, `commons_categories`, `commons_geotags`,
-- `commons_captions` and `commons_statements` all carry, and this table is where it becomes a
-- title you can read.
--
-- `namespace` 6 is File, 14 is Category, 0 is a gallery page, 10 a template, 4 a project page.
-- Commons has no articles in the Wikipedia sense; namespace 0 holds curated galleries.
--
-- `title` is in page-title form with underscores and without the namespace prefix, which is how
-- MediaWiki stores it and how it joins to `commons_files.name`. Wikidata's sitelinks use spaces
-- instead, so a join to `datasets.wikidata_sitelinks` needs `replaceAll(title, '_', ' ')`.
ATTACH TABLE datasets.commons_pages UUID '16b9ad99-7fc9-57b4-8bc9-421bc514d65b'
(
    page_id UInt64,
    namespace Int32 COMMENT '6 = File, 14 = Category, 0 = gallery, 10 = Template, 4 = Commons project page',
    title String COMMENT 'Underscored, without the namespace prefix',
    is_redirect Bool,
    length UInt32 COMMENT 'Bytes of the description page wikitext, not of the file',
    touched DateTime('UTC') COMMENT 'When MediaWiki last invalidated the page cache - not the last edit',
    content_model LowCardinality(String),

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
ORDER BY (namespace, title)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
