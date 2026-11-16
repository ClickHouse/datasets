-- The DOJ Epstein files, OCR'd: 203,034 pages of the official production.
--
-- The United States Department of Justice released its Jeffrey Epstein investigative files as
-- scanned images carrying Bates numbers (EFTA00000001 onwards) - the sequential stamps a legal
-- production puts on every page. The scans have no text layer, so they are unsearchable as
-- published. This is an OCR of that production, taken from the `svetfm/epstein-fbi-files`
-- dataset on Hugging Face (CC BY 4.0), one row per page.
--
--     SELECT bates_number, page, substring(text, 1, 200)
--     FROM datasets.epstein_files
--     WHERE text ILIKE '%flight log%' AND ocr_confidence > 0.8
--     LIMIT 20
--
-- This is OCR, not the document. It is better than it first looks, and the difference between
-- the two ways of counting is worth stating because each is misleading alone.
--
-- BY DOCUMENT the corpus looks half unusable: of 8,150 documents, 2,307 produced no text at all
-- and score exactly 0, and the median document confidence is 0.54. BY PAGE it is good: 193,610
-- of 203,034 pages (95%) come from documents scoring above 0.9, only 1,517 pages are blank, and
-- the page-weighted mean confidence is 0.977. Both are true - the unreadable documents are
-- overwhelmingly single pages, while the long ones scanned cleanly.
--
--     SELECT countIf(text = '') AS blank, count() AS pages,      -- 1,517 and 203,034
--            round(avg(ocr_confidence), 3) AS conf               -- 0.977
--     FROM datasets.epstein_files
--
-- What survives from that is the rule: `ocr_confidence` is not a footnote, and ABSENCE OF A
-- Phrase from this table is not evidence the phrase is absent from the files. Nine thousand
-- pages are blank or came from a document the engine could not read.
--
-- `ocr_confidence` IS PER DOCUMENT, NOT PER PAGE. The source scores a whole document and that
-- score is repeated on each of its pages, so a high-confidence document may still contain an
-- illegible page and vice versa. There is no per-page score to be had.
--
-- The Bates number is the citation and is what makes a row traceable back to the released PDF.
-- Most are of the form EFTA00004210. Some documents in the production are court exhibits that
-- the source identifies by title instead - "A. Evidence List from US v. Maxwell, 1.20-cr-00330
-- (SDNY 2020)" - so the column is a String and not every value is a stamp.
--
-- On what is and is not here. This is the official DOJ production, which the Department
-- redacted before releasing. Nothing is unredacted here and nothing has been reconstructed:
-- where the page is blacked out, the OCR reads blackout. No third-party "complete" or
-- de-redacted compilation is used, and the victims' names the Department withheld stay
-- withheld. The House Oversight Committee's 2025 releases are a larger and different body of
-- material; they are published through Google Drive and Dropbox rather than a durable endpoint
-- and are not loaded here. See the README.
ATTACH TABLE datasets.epstein_files UUID 'abff68d6-b95b-5028-800a-fd7d303a5a4a'
(
    -- The production stamp, 'EFTA00004210', or a court exhibit's title. The citation.
    bates_number String,
    page UInt32,                                -- 1-based, within the document
    -- Pages found in this document, counted from its own page markers. NOT the source's
    -- `page_count` field, which reads 1 for 7,935 of the 8,150 records regardless of how many
    -- pages the document has - EFTA00005102 declares 1 and contains 100 - and is discarded.
    page_count UInt32,
    -- The source's OCR confidence for the WHOLE document, 0 to 1, repeated on every page of it.
    -- 0 means the engine returned nothing; see above before trusting any absence.
    ocr_confidence Float32,
    text String,                                -- the OCR of this page, verbatim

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
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
-- By Bates number, which is the production's own order and therefore the order the documents
-- were produced in; page completes the key.
ORDER BY (bates_number, page)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
