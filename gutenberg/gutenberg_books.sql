-- Project Gutenberg: every one of the ~79,000 ebooks it has published since 1971 - what is known
-- about each, and the book itself.
--
-- Metadata and full text in one table on purpose. The texts are about 40 GB and the metadata a few
-- hundred megabytes, but ClickHouse reads only the columns a query names, so `SELECT title, downloads
-- ORDER BY downloads DESC` never touches `text` and costs the same as it would in a narrow table.
-- One table is one thing to attach and one thing to explain.
--
-- This comes from the RDF catalogue Project Gutenberg publishes for machines and from one of their
-- rsync mirrors. Their website itself is for human readers and scraping it earns an IP ban.
ATTACH TABLE datasets.gutenberg_books UUID '42d3f7be-7628-51fe-8c92-e2dab0f17a37'
(
    book_id UInt32,                        -- the number in the gutenberg.org/ebooks/N URL
    title String,
    alt_title String,                      -- an alternative title, where one is recorded
    authors Array(String),                 -- 'Austen, Jane'; includes editors, translators, illustrators
    author_years Array(String),            -- 'birth-death', parallel to authors, empty where unknown
    author_pages Array(String),            -- Wikipedia URL, parallel to authors
    language LowCardinality(String),       -- the first language; 63,155 of these are 'en'
    languages Array(LowCardinality(String)),
    subjects Array(String),                -- Library of Congress subject headings
    lcc Array(LowCardinality(String)),     -- Library of Congress classification, e.g. 'PR' for English lit
    bookshelves Array(String),             -- Gutenberg's own curated shelves
    type LowCardinality(String),           -- Text, Sound, Image, Dataset, MovingImage...
    issued Date32,                         -- when Gutenberg published it; 1971 onwards, so Date32
    rights LowCardinality(String),
    downloads UInt32,                      -- in the 30 days before the catalogue was generated
    summary String,                        -- Gutenberg's machine-generated precis (marc520)
    credits String,                        -- who transcribed and proofread it (marc508)
    reading_ease Nullable(Float32),        -- Flesch reading ease, where it was computed
    formats Array(LowCardinality(String)), -- MIME types this book is available in

    -- The book. Empty for the items that have no plain text at all - the catalogue also lists sound
    -- recordings and images - and for anything not yet fetched.
    filename String,                       -- '1342-0.txt'; the -0 suffix is Gutenberg's UTF-8 edition
    text String CODEC(ZSTD(6)),            -- prose, which unlike astrometry compresses very well
    -- Gutenberg wraps each work in a header and a license footer. Those are not incidental - the
    -- license is what permits redistributing the packaged edition - so they are left in place and
    -- these mark where the work itself begins and ends. Both zero when there is no text.
    header_end UInt32,
    footer_start UInt32,

    retrieved_at DateTime,

    -- Full-text search over `text`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(text, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX text_text(text) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(text)) GRANULARITY 1
)
-- Replacing on book_id: the catalogue rows land first so the table is complete and queryable
-- immediately, and a row with the text in it replaces the one without when the text arrives.
-- Mutations are not available on this storage, so the text cannot be filled into an existing row.
ENGINE = ReplacingMergeTree(retrieved_at)
ORDER BY book_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
