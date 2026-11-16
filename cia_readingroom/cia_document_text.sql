-- The OCR of each declassified document.
--
-- Scanned typescript from the 1940s to the 1990s, much of it carbon copy, much of it stamped
-- and redacted. The OCR is correspondingly rough; see the dataset README. Joined to
-- cia_documents on `doc_id`.
ATTACH TABLE datasets.cia_document_text UUID '97f53369-a9b3-595d-8d5d-6a070b82cc71'
(
    doc_id String,
    chars UInt32 COMMENT 'Length of the OCR, which is the quickest way to find the documents that are a single redacted page',
    text String CODEC(ZSTD(9)),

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
ORDER BY doc_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
