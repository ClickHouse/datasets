-- FineWeb: 25.9 billion English web pages from 110 Common Crawl snapshots, cleaned and deduplicated.
--
-- Hugging Face's FineWeb (HuggingFaceFW/fineweb, ODC-By 1.0) is the text of every English page
-- that survived its pipeline - URL filtering, language identification, Gopher and C4 quality
-- filters, and MinHash deduplication within each crawl - from CC-MAIN-2013-20 to CC-MAIN-2025-26.
-- One row per page, the `default` configuration in full: every `data/<dump>/*.parquet` file at
-- the pinned revision. The `sample-*` configurations are random subsets of these same rows and
-- are not loaded a second time.
--
--     SELECT dump, count() AS pages, sum(token_count) AS tokens
--     FROM datasets.fineweb
--     WHERE domain = 'clickhouse.com'
--     GROUP BY dump ORDER BY dump
--
-- Deduplication was per crawl, never across crawls, so a page that stayed online is here once for
-- every crawl that fetched it. `(domain, url)` is the sort key, so all the copies of a URL sit
-- side by side: `LIMIT 1 BY url` with `ORDER BY date DESC` takes the latest of each.
ATTACH TABLE datasets.fineweb UUID '6216f095-8021-5e2e-906f-2962e4359d1c'
(
    -- The host of `url` without a leading 'www.', which is what "one website" usually means here.
    -- domainWithoutWWW() returns '' for a fully qualified host with a trailing dot
    -- ('www.rom.on.ca.', 868,265 pages), so those are taken from the URL by hand and the dot is
    -- dropped; no row has an empty domain.
    domain String,
    url String,
    dump LowCardinality(String),                -- the Common Crawl snapshot, 'CC-MAIN-2013-20'
    date DateTime('UTC'),                       -- when Common Crawl fetched the page
    -- FineWeb's id is '<urn:uuid:...>', the WARC-Record-ID of the page in the crawl; stored as the
    -- UUID inside it. toString(id) and the WARC record's header agree, without the wrapper.
    id UUID,
    text String,                                -- the extracted text (trafilatura), verbatim
    language LowCardinality(String),            -- always 'en': FineWeb is the English subset
    language_score Float64,                     -- fastText's confidence that the page is English
    token_count UInt32,                         -- GPT-2 tokens in `text`
    file_path String,                           -- the Common Crawl WARC file the page came from

    -- Full-text search over `text`, case-insensitively: `hasToken(text, 'Word')`,
    -- `hasAllTokens(text, 'two words')`, `hasAnyTokens`. LIKE and position() do not use it and
    -- read the column whole. See "Full-text search" in the top-level README.
    INDEX text_text(text) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(text)) GRANULARITY 1
)
ENGINE = MergeTree
-- No PARTITION BY (see the top-level README). By site, then page: a website's pages are one range.
ORDER BY (domain, url)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
