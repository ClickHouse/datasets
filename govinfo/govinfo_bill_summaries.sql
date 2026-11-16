-- The Congressional Research Service's plain-language summary of a bill, rewritten at each
-- stage it reaches.
--
-- A bill introduced and then amended has several, distinguished by `action_desc`. The text
-- is the HTML the CRS wrote; extractTextFromHTML(text) gives the prose.
ATTACH TABLE datasets.govinfo_bill_summaries UUID '096a1e3e-cd09-5cdb-9d82-07213142c035'
(
    bill_id String COMMENT 'congress-type-number, lowercase: 118-hr-1. How a bill is cited everywhere else',
    congress UInt16,
    bill_type LowCardinality(String) COMMENT 'hr, s, hres, sres, hjres, sjres, hconres, sconres',
    number UInt32,
    version_code LowCardinality(String),
    action_date Date32,
    action_desc String COMMENT 'The stage this summary describes: Introduced in House, Passed Senate amended',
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
ORDER BY (congress, bill_type, number, action_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
