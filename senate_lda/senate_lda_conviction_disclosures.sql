-- Criminal convictions of lobbyists disclosed on filings: since the Honest Leadership and Open
-- Government Act of 2007 a registrant must disclose any lobbyist convicted of bribery, extortion,
-- embezzlement, illegal kickbacks, tax evasion, fraud, conflicts of interest, false statements,
-- perjury or money laundering. One row per disclosure per filing; a disclosure repeats on every
-- report that names the lobbyist.
--
--     SELECT last_name, first_name, any(date), any(description), count() AS filings
--     FROM datasets.senate_lda_conviction_disclosures FINAL GROUP BY lobbyist_id, last_name, first_name
--
-- Senate Office of Public Records (lda.gov), public domain; see senate_lda_filings.
ATTACH TABLE datasets.senate_lda_conviction_disclosures UUID 'a3e26570-9304-532d-aee4-cf104d3d6b29'
(
    filing_uuid UUID,
    disclosure_index UInt16,
    filing_year UInt16,
    registrant_id UInt32,
    client_id UInt32,
    lobbyist_id UInt32,
    first_name String,
    middle_name String,
    last_name String,
    date Nullable(Date32) COMMENT 'Date of the conviction',
    description String,
    fetched_at DateTime
)
ENGINE = ReplacingMergeTree(fetched_at)
ORDER BY (filing_year, filing_uuid, disclosure_index)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
