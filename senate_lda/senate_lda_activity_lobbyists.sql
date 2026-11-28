-- The lobbyists named on each lobbying activity, one row per lobbyist per activity, with the
-- covered positions they declared: the government jobs they held in the previous twenty years
-- (two before 2008), which is how the revolving door between Capitol Hill and K Street is
-- recorded.
--
--     SELECT first_name, last_name, covered_position FROM datasets.senate_lda_activity_lobbyists FINAL
--     WHERE covered_position ILIKE '%chief of staff%' AND filing_year = 2025 LIMIT 20
--
-- `lobbyist_id` is the Senate's id for the person; names are as filed on each report.
--
-- Senate Office of Public Records (lda.gov), public domain; see senate_lda_filings.
ATTACH TABLE datasets.senate_lda_activity_lobbyists UUID '5dc7c7ef-f83c-53d4-874a-94a8b627b78d'
(
    lobbyist_id UInt32,
    filing_uuid UUID,
    activity_index UInt16,
    lobbyist_index UInt16 COMMENT 'Position of the lobbyist within the activity, from 0',
    filing_year UInt16,
    filing_period LowCardinality(String),
    registrant_id UInt32,
    client_id UInt32,
    general_issue_code LowCardinality(String),
    prefix LowCardinality(String),
    first_name String,
    nickname String,
    middle_name String,
    last_name String,
    suffix LowCardinality(String),
    covered_position String COMMENT 'Government positions held, as declared; ''N/A'' or empty for none',
    new Nullable(Bool) COMMENT 'Newly listed on this registrant''s reports',
    fetched_at DateTime
)
ENGINE = ReplacingMergeTree(fetched_at)
ORDER BY (lobbyist_id, filing_uuid, activity_index, lobbyist_index)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
