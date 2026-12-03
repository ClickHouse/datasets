-- Every page of every Wikipedia, in every language, in every namespace.
--
-- From the Wikimedia `pages-meta-current` XML dumps. Text is CC BY-SA 4.0 and some of it is
-- additionally GFDL; see the README, because unlike most of this collection the license
-- asks something of you.
--
-- `pages-meta-current` and not `pages-articles`, which is the whole point: the articles are
-- 56% of the pages and the rest is what makes a wiki a wiki. Talk pages where the argument
-- happened, user pages, the templates that generate half of what a reader sees, categories,
-- Lua modules, the project namespace where the rules are written. One row a page, carrying
-- its current revision.
--
-- One dump per wiki, not an archive of dumps: `dump_date` records which run each wiki came
-- from, and they will differ by days because Wikimedia dumps the wikis on a rolling
-- schedule. For history, `mediawiki_history` has every revision's metadata and
-- `wikipedia_edits` has the live stream.
ATTACH TABLE datasets.wikipedia UUID '9310461b-6082-5da7-94cd-ae9ffed60d50'
(
    wiki LowCardinality(String) COMMENT 'Database name: enwiki, dewiki, cebwiki',
    lang LowCardinality(String) COMMENT 'The language code on its own, for joining to anything else',
    dump_date Date COMMENT 'Which dump run this page came from',
    page_id UInt64,
    namespace Int32 COMMENT '0 article, 1 talk, 2 user, 4 project, 6 file, 10 template, 14 category, 828 module - join wikipedia_namespaces for the local name',
    title String COMMENT 'Including the namespace prefix as the wiki writes it, so Template:Ghjennaghju',
    redirect String COMMENT 'The target where this page is a redirect, empty otherwise. A fifth of all pages are redirects',
    revision_id UInt64,
    parent_id UInt64 COMMENT 'The revision this one replaced; 0 for a page created and never edited',
    revision_time DateTime,
    contributor String COMMENT 'Username, or the IP address for an anonymous edit',
    contributor_id UInt64 COMMENT '0 for an anonymous edit',
    is_minor Bool,
    comment String COMMENT 'The edit summary',
    model LowCardinality(String) COMMENT 'wikitext for nearly everything; Scribunto for Lua modules, json for some data pages',
    format LowCardinality(String),
    text_bytes UInt32 COMMENT 'Length of the source in bytes, which is what the wiki itself reports',
    text String COMMENT 'The source. Wikitext, not rendered HTML - templates are unexpanded' CODEC(ZSTD(3)),

    -- Full-text search over `text` and `comment` and `title`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(text, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX text_text(text) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(text)) GRANULARITY 1,
    INDEX comment_text(comment) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(comment)) GRANULARITY 1,
    INDEX title_text(title) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(title)) GRANULARITY 1
)
ENGINE = MergeTree
-- Title rather than page_id: the question is almost always "this article, in this language",
-- and the namespace in front of it means a scan of one namespace reads a contiguous run.
-- No PARTITION BY, as everywhere here - every partition is another set of objects to create
-- and merge on a disk that charges by the file.
ORDER BY (wiki, namespace, title)
SETTINGS disk = 'datasets', index_granularity = 1024, refresh_parts_interval = 86400;
