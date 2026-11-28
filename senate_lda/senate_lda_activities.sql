-- The lobbying activities of each filing: one row per issue area a report lists, with the
-- specific issues in the filer's own words (bill numbers, agencies, programmes), the houses and
-- agencies contacted, and the lobbyists who worked on it.
--
--     SELECT general_issue_code, count() FROM datasets.senate_lda_activities FINAL
--     WHERE filing_year = 2025 GROUP BY general_issue_code ORDER BY 2 DESC
--
-- `description` is the "specific lobbying issues" text and is where bill numbers live. For filings
-- posted before 2021-02-14 the government entities are those of the whole filing, repeated on each
-- activity - a limitation of the Senate's legacy data, not of this table.
--
-- Senate Office of Public Records (lda.gov), public domain; see senate_lda_filings.
ATTACH TABLE datasets.senate_lda_activities UUID '1a8c2c9b-22fe-52e6-b99b-0590bb2e7ef2'
(
    filing_uuid UUID,
    activity_index UInt16 COMMENT 'Position of the activity within the filing, from 0',
    filing_year UInt16,
    filing_period LowCardinality(String),
    filing_type LowCardinality(String),
    registrant_id UInt32,
    client_id UInt32,
    general_issue_code LowCardinality(String) COMMENT 'One of the LDA issue codes, e.g. TAX, HCR (health), DEF, BUD, TRD, ENG',
    description String COMMENT 'Specific lobbying issues, as written by the filer',
    foreign_entity_issues String,
    government_entities Array(LowCardinality(String)) COMMENT 'Houses of Congress and agencies contacted',
    lobbyist_ids Array(UInt32),
    fetched_at DateTime
)
ENGINE = ReplacingMergeTree(fetched_at)
ORDER BY (filing_year, filing_uuid, activity_index)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
