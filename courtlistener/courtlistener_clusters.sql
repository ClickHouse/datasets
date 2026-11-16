-- One row a decided case: who the parties were, when it was decided, by whom, and whether
-- anybody has cited it since.
--
-- CourtListener calls this a cluster because a case can produce several opinion documents -
-- a majority, a dissent, concurrences - and they cluster under one decision. The documents
-- are in courtlistener_opinions; the docket the case was filed under is in
-- courtlistener_dockets; the reporter citations are in courtlistener_citations.
ATTACH TABLE datasets.courtlistener_clusters UUID 'd011f4cf-ad53-57c1-955a-ede3e68b1e4a'
(
    id UInt64,
    docket_id UInt64,
    date_filed Date32 COMMENT 'When the decision was handed down. The record starts in the 1750s, which is why this is Date32',
    date_filed_is_approximate Bool,
    case_name String COMMENT 'Smith v. Jones',
    case_name_short String,
    case_name_full String,
    judges String COMMENT 'Free text as printed, not ids; the ids are on the opinions',
    precedential_status LowCardinality(String) COMMENT 'Published, Unpublished, Errata, Separate, In-chambers, Relating-to, Unknown',
    citation_count UInt32 COMMENT 'How many later opinions cite this one, as counted by CourtListener',
    source LowCardinality(String) COMMENT 'Which ingest the case came from: C court website, R RECAP, L Lawbox, M merged, H Harvard, Z others',
    attorneys String,
    nature_of_suit String,
    posture String,
    syllabus String COMMENT 'The reporter headnote, where the reporter wrote one',
    headnotes String,
    summary String,
    disposition String,
    history String,
    procedural_history String,
    other_dates String,
    cross_reference String,
    correction String,
    arguments String,
    headmatter String,
    scdb_id String COMMENT 'Supreme Court Database id, for the Supreme Court cases it covers',
    scdb_decision_direction UInt8 COMMENT '1 conservative, 2 liberal, 3 unspecifiable, 0 not coded',
    scdb_votes_majority UInt8,
    scdb_votes_minority UInt8,
    blocked Bool COMMENT 'Excluded from search engines at a party request; the text is still here',
    slug String,
    date_created DateTime,

    -- Full-text search over `headmatter` and `summary`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(headmatter, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX headmatter_text(headmatter) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(headmatter)) GRANULARITY 1,
    INDEX summary_text(summary) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(summary)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (date_filed, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
