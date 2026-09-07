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
    INDEX idx_container container_title TYPE bloom_filter GRANULARITY 4
)
ENGINE = ReplacingMergeTree(indexed)
ORDER BY doi
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 3600;
