-- The Crossref metadata corpus: one row per registered DOI - journal articles, books, chapters,
-- preprints, datasets, standards and dissertations - as deposited by the publisher.
-- ReplacingMergeTree on `indexed`: publishers revise deposits indefinitely, and Crossref returns the
-- same DOI with a later `indexed` time when they do.
ATTACH TABLE datasets.crossref_works UUID '589bf3c2-2128-5361-8655-f47ecfd80c7f'
(
    doi String,
    type LowCardinality(String),                -- journal-article, book-chapter, posted-content, ...
    title String,                               -- the first title; a few works deposit several
    subtitle String,
    container_title String,                     -- the journal, book or proceedings
    short_container_title String,
    publisher LowCardinality(String),
    member UInt32,                              -- the Crossref member that deposited it
    prefix LowCardinality(String),              -- the DOI prefix, '10.1067'
    published Nullable(Date32),                 -- month and day default to 1 when only a year is given
    created DateTime,                           -- first registered with Crossref
    deposited DateTime,                         -- last deposit by the publisher
    indexed DateTime,                           -- last time Crossref reindexed it
    volume String,
    issue String,
    page String,
    article_number String,
    issn Array(String),
    isbn Array(String),
    language LowCardinality(String),
    url String,
    subject Array(LowCardinality(String)),      -- withdrawn from the API in 2024; empty on newer works
    authors Array(Tuple(
        given String,
        family String,
        sequence String,                        -- 'first' or 'additional'
        orcid String,
        affiliation Array(String))),
    author_count UInt16,
    reference_count UInt32,                     -- as declared by the publisher
    is_referenced_by_count UInt32,              -- citations Crossref knows of
    license Array(String),
    funders Array(Tuple(name String, doi String, awards Array(String))),
    abstract String,                            -- JATS XML where the publisher deposited one
    INDEX idx_container container_title TYPE bloom_filter GRANULARITY 4,

    -- Full-text search over `abstract` and `title`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(abstract, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX abstract_text(abstract) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(abstract)) GRANULARITY 1,
    INDEX title_text(title) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(title)) GRANULARITY 1
)
ENGINE = ReplacingMergeTree(indexed)
ORDER BY doi
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
