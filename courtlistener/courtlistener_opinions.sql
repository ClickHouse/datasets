-- The text of every opinion CourtListener holds: around ten million of them, from the
-- Supreme Court of the United States down to state trial courts, 1754 to last quarter.
--
-- One row is one opinion document, which is not the same as one case. A case decided with a
-- dissent and two concurrences is four rows here and one row in courtlistener_clusters, which
-- is what `cluster_id` points at. `type` says which it is.
--
-- `text` is markup more often than not; see the dataset README. extractTextFromHTML() turns
-- it into prose at query time, and `text_format` says what it started as.
ATTACH TABLE datasets.courtlistener_opinions UUID '3543d86b-4482-583f-a2c8-86b3175179ab'
(
    id UInt64,
    cluster_id UInt64 COMMENT 'The case this opinion belongs to; joins to courtlistener_clusters',
    type LowCardinality(String) COMMENT '010combined, 020lead, 030concurrence, 040dissent and so on; the number is a sort order',
    author_id UInt32 COMMENT 'Judge id in CourtListener people database; 0 where unknown',
    author_str String COMMENT 'The author as the document names them, which is often all there is',
    joined_by_str String,
    per_curiam Bool COMMENT 'Issued by the court rather than over a named judge',
    page_count UInt32,
    sha1 String,
    download_url String COMMENT 'Where CourtListener fetched it from',
    extracted_by_ocr Bool COMMENT 'The text came out of a scan, so expect OCR noise',
    date_created DateTime COMMENT 'When CourtListener ingested it, not when it was decided',
    date_modified DateTime,
    text String CODEC(ZSTD(9)) COMMENT 'The best available rendering of the opinion. Usually markup - use extractTextFromHTML(text)',
    text_format LowCardinality(String) COMMENT 'Which of the sources text came from: plain, html, html-lawbox, html-columbia, html-anon-2020, xml-harvard, xml-scan',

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
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
