-- Semi-annual contribution reports (LD-203), since mid-2008: every registrant and every
-- registered lobbyist must report, twice a year, their political contributions of $200 or more to
-- federal candidates, leadership PACs and parties, and payments for events honouring members of
-- Congress, presidential libraries and inaugural committees. One row per report; the individual
-- contributions are in senate_lda_contribution_items.
--
--     SELECT filer_type, count(), countIf(no_contributions) FROM datasets.senate_lda_contributions FINAL
--     WHERE filing_year = 2024 GROUP BY filer_type
--
-- A report filed by a lobbyist has `lobbyist_id` set; one filed by the organisation has it 0.
--
-- Senate Office of Public Records (lda.gov), public domain; see senate_lda_filings.
ATTACH TABLE datasets.senate_lda_contributions UUID '96a908ed-11f1-53a8-bea0-cf610ba11f33'
(
    filing_uuid UUID,
    filing_type LowCardinality(String) COMMENT 'MM mid-year, YY year-end, and their amendments',
    filing_year UInt16,
    filing_period LowCardinality(String),
    filer_type LowCardinality(String) COMMENT 'organization or lobbyist',
    dt_posted DateTime64(0, 'UTC'),
    registrant_id UInt32,
    house_registrant_id Nullable(UInt32),
    registrant_name String,
    lobbyist_id UInt32 COMMENT '0 for a report filed by the organisation',
    lobbyist_prefix LowCardinality(String),
    lobbyist_first_name String,
    lobbyist_nickname String,
    lobbyist_middle_name String,
    lobbyist_last_name String,
    lobbyist_suffix LowCardinality(String),
    contact_name String,
    comments String,
    address_1 String,
    address_2 String,
    city String,
    state LowCardinality(String),
    zip String,
    country LowCardinality(String),
    no_contributions Nullable(Bool) COMMENT 'The filer declared nothing to report',
    pacs Array(String) COMMENT 'PACs the filer establishes or controls',
    item_count UInt32,
    filing_document_url String,
    fetched_at DateTime
)
ENGINE = ReplacingMergeTree(fetched_at)
ORDER BY (filing_year, filing_uuid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
