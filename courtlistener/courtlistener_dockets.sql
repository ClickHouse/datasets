-- The docket a case was filed under: its number, its court, its dates, and what it was about.
--
-- A docket is the court's own file, so there is one whether or not anybody wrote an opinion,
-- and the RECAP archive contributes millions of federal dockets that have no opinion at all.
-- courtlistener_clusters.docket_id points here.
ATTACH TABLE datasets.courtlistener_dockets UUID '72d2cc02-e59b-5731-bca1-8916a037a273'
(
    id UInt64,
    court_id LowCardinality(String) COMMENT 'Joins to courtlistener_courts',
    case_name String,
    case_name_short String,
    case_name_full String,
    docket_number String COMMENT 'As the court writes it: 1:17-cv-02041',
    docket_number_core String COMMENT 'Normalised to the PACER form, for joining across sources',
    date_filed Date32,
    date_terminated Date32,
    date_argued Date32,
    date_reargued Date32,
    date_cert_granted Date32,
    date_cert_denied Date32,
    date_last_filing Date32,
    cause String COMMENT 'The statute the suit was brought under, as PACER records it',
    nature_of_suit String,
    jury_demand LowCardinality(String),
    jurisdiction_type LowCardinality(String),
    assigned_to_str String,
    referred_to_str String,
    panel_str String,
    appeal_from_str String,
    source UInt8 COMMENT 'A bitfield of where the docket came from: 1 RECAP, 2 court website, 4 Columbia, 8 IDB, 16 Harvard',
    pacer_case_id String,
    view_count UInt32,
    slug String,
    date_created DateTime,

    -- Full-text search over `case_name`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(case_name, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX case_name_text(case_name) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(case_name)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
