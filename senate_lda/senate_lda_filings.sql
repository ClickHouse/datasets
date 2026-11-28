-- Every filing under the Lobbying Disclosure Act since 1999: registrations (LD-1), the quarterly
-- (half-yearly before 2008) activity reports (LD-2), their amendments and terminations. One row per
-- filing, with the registrant (the lobbying firm, or the organisation lobbying for itself), the
-- client, the money and the issues.
--
--     SELECT client_name, sum(income) AS paid_to_firms
--     FROM datasets.senate_lda_filings FINAL
--     WHERE filing_year = 2025 GROUP BY client_name ORDER BY paid_to_firms DESC LIMIT 10
--
-- Money: a firm lobbying for a client reports its `income` from that client; an organisation
-- lobbying on its own behalf reports its `expenses`. Amounts under the reporting threshold ($5,000
-- a quarter for income, $12,500 for expenses, since 2008) are NULL, which means "less than", not
-- zero. An amendment (filing_type 1A to 4A) restates the original report, so a sum over every
-- filing counts a restated quarter twice; the README shows how to keep the last version.
--
-- ReplacingMergeTree: the loader re-reads recent months, and the same filing arriving twice
-- collapses to one row on merge. Count with FINAL, or uniqExact(filing_uuid), to be exact.
--
-- Senate Office of Public Records, Lobbying Disclosure Act database (lda.gov), public domain.
-- The Senate asks users to cite the retrieval date and to state that it "cannot vouch for the data
-- or analyses derived from these data after the data have been retrieved from LDA.gov."
ATTACH TABLE datasets.senate_lda_filings UUID 'e3246137-ac1d-5ff9-9852-3421afb58375'
(
    filing_uuid UUID,
    filing_type LowCardinality(String) COMMENT 'RR registration, RA its amendment; Q1-Q4 quarterly reports (MM, YY half-yearly before 2008); 1A-4A amendments, 1T-4T terminations, @ termination amendments; a Y suffix means no activity',
    filing_type_display LowCardinality(String),
    filing_year UInt16,
    filing_period LowCardinality(String) COMMENT 'first_quarter to fourth_quarter, mid_year, year_end',
    dt_posted DateTime64(0, 'UTC') COMMENT 'When the Senate posted the filing; a few legacy rows carry dates like 1905 and 1940',
    termination_date Nullable(Date32),
    income Nullable(Decimal(18, 2)) COMMENT 'Income from this client in the period, for a firm lobbying for others; NULL when under the reporting threshold',
    expenses Nullable(Decimal(18, 2)) COMMENT 'Lobbying expenses, for an organisation lobbying for itself; NULL when under the threshold',
    expenses_method LowCardinality(String) COMMENT 'a, b or c: LDA, IRS 162(e) or 6033(b) accounting',
    posted_by_name String,
    registrant_id UInt32 COMMENT 'Senate registrant id',
    house_registrant_id Nullable(UInt32) COMMENT 'The same registrant''s House id',
    registrant_name String,
    registrant_description String,
    registrant_contact_name String,
    registrant_country LowCardinality(String),
    registrant_ppb_country LowCardinality(String) COMMENT 'Principal place of business',
    registrant_address_1 String,
    registrant_address_2 String,
    registrant_different_address Nullable(Bool),
    registrant_city String,
    registrant_state LowCardinality(String),
    registrant_zip String,
    client_id UInt32 COMMENT 'Senate client id; the same organisation hiring two firms has two',
    client_registrant_client_id String COMMENT 'The client''s number within its registrant',
    client_name String,
    client_general_description String,
    client_government_entity Nullable(Bool) COMMENT 'The client is a state or local government, or one of its agencies',
    client_self_select Nullable(Bool) COMMENT 'The registrant lobbies for itself',
    client_state LowCardinality(String),
    client_country LowCardinality(String),
    client_ppb_state LowCardinality(String),
    client_ppb_country LowCardinality(String),
    client_effective_date Nullable(Date32),
    issue_codes Array(LowCardinality(String)) COMMENT 'The general issue code of each lobbying activity, in order (TAX, HCR, DEF, ...)',
    lobbyist_ids Array(UInt32) COMMENT 'Every lobbyist named on any activity, distinct',
    activity_count UInt16,
    foreign_entity_count UInt16,
    affiliated_organization_count UInt16,
    conviction_disclosure_count UInt16,
    filing_document_url String COMMENT 'The filing as filed, HTML or PDF',
    filing_document_content_type LowCardinality(String),
    fetched_at DateTime COMMENT 'When the loader read the filing; the latest copy wins'
)
ENGINE = ReplacingMergeTree(fetched_at)
ORDER BY (filing_year, filing_uuid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
