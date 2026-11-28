-- The individual contributions on each LD-203 report: who gave (the lobbyist, the firm or its
-- PAC), to whom (a campaign committee, a leadership PAC, a party, an event), in honour of whom
-- (the member of Congress), how much and when.
--
--     SELECT honoree_name, sum(amount) FROM datasets.senate_lda_contribution_items FINAL
--     WHERE filing_year = 2024 AND contribution_type = 'feca'
--     GROUP BY honoree_name ORDER BY 2 DESC LIMIT 20
--
-- `contribution_type`: feca (a contribution under federal election law), he (honorary expenses:
-- an event or award honouring a covered official), me (meeting expenses), ple (presidential
-- library), pic (presidential inaugural committee). Honoree names are as typed by the filer.
--
-- Senate Office of Public Records (lda.gov), public domain; see senate_lda_filings.
ATTACH TABLE datasets.senate_lda_contribution_items UUID 'd29ea25d-97e3-5877-bee7-e3d9dda99f04'
(
    filing_uuid UUID COMMENT 'The report; joins senate_lda_contributions',
    item_index UInt32,
    filing_year UInt16,
    filing_period LowCardinality(String),
    registrant_id UInt32,
    lobbyist_id UInt32,
    contribution_type LowCardinality(String) COMMENT 'feca, he, me, ple or pic',
    contributor_name String,
    payee_name String,
    honoree_name String,
    amount Nullable(Decimal(18, 2)),
    date Nullable(Date32),
    fetched_at DateTime
)
ENGINE = ReplacingMergeTree(fetched_at)
ORDER BY (filing_year, filing_uuid, item_index)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
