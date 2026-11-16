-- Every document the Federal Register has published since 2000: every rule an agency made,
-- every rule it proposed, every notice it gave, and every executive order and proclamation
-- the President signed.
--
-- From govinfo's FR bulk data, which is the Office of the Federal Register's own XML. Works
-- of the US government; public domain.
--
-- One row a document. The Federal Register is where United States regulation actually
-- happens - a rule is not law until it appears here - so this is the administrative state
-- as a table: who regulated what, when, under which authority, and in how many words.
ATTACH TABLE datasets.govinfo_fr_documents UUID '55d9f480-0e70-5262-8ef9-943c52a861fa'
(
    date Date32 COMMENT 'The issue this appeared in. The Register publishes every federal working day',
    volume UInt16 COMMENT 'One volume a year: volume 65 is 2000, volume 90 is 2025',
    issue UInt16 COMMENT 'The issue number within the volume',
    doc_type LowCardinality(String) COMMENT 'rule, proposed_rule, notice, presidential, correction',
    doc_subtype LowCardinality(String) COMMENT 'For presidential documents: executive_order, proclamation, presidential_memorandum, presidential_notice, presidential_order. Empty otherwise',
    designation String COMMENT 'How a presidential document names itself: "Executive Order 14133 of December 30, 2024"',
    fr_doc_number String COMMENT 'The Federal Register document number, 2024-31204. How regulations.gov and the agencies cite back to it',
    agency String COMMENT 'The department, as printed: DEPARTMENT OF HOMELAND SECURITY',
    sub_agencies Array(String) COMMENT 'The components within it, where the document names them',
    cfr_refs Array(String) COMMENT 'The parts of the Code of Federal Regulations the document touches',
    rin Array(String) COMMENT 'Regulation Identifier Number, which follows a rulemaking across the Unified Agenda',
    subject String,
    action String COMMENT 'The one-line ACTION field: "Final rule", "Notice of meeting"',
    summary String COMMENT 'The SUMMARY the agency wrote',
    dates_text String COMMENT 'The DATES field as prose - effective dates, comment deadlines. Not parsed, because it is not parseable',
    page_start UInt32 COMMENT 'Pagination runs continuously through a volume, so this also orders the year',
    page_end UInt32,
    billing_code String,
    text String COMMENT 'The whole document, tags stripped',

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
ORDER BY (date, page_start)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
