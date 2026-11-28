-- Every position of every Form 13F since 2013: one row per security per manager per report.
--
-- The INFOTABLE of the SEC's data sets, with the manager's CIK, the filing date, the report's
-- quarter and its type carried over from the filing so that "who holds this CUSIP" and "what
-- did this manager hold" are single-table queries.
--
-- Two things to know. value is as filed, which is thousands of dollars before 2023-01-03 and
-- dollars after - value_usd is dollars throughout. And amendments are rows too: a 13F-HR/A
-- either restates the report or adds to it (sec_edgar_13f_coverpages.amendment_type), so summing
-- every row of a quarter counts restated holdings twice.
--
--     SELECT cik, sum(value_usd) FROM sec_edgar_13f_holdings
--     WHERE cusip = '037833100' AND period_of_report = '2026-06-30' AND submission_type = '13F-HR'
--     GROUP BY cik ORDER BY 2 DESC LIMIT 10
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_13f_holdings UUID '2a3d0f03-ea74-5d96-af1c-6d87082b4fa5'
(
    unit LowCardinality(String) COMMENT 'The zip this row came from: ''2013q2'' to ''2023q4'' by quarter, then the filing window, ''01jun2026-31aug2026''',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    infotable_sk UInt64,
    name_of_issuer String,
    title_of_class String,
    cusip String COMMENT 'Nine-character CUSIP of the security as the manager reported it',
    figi String,
    value Nullable(Int64) COMMENT 'Market value as filed: thousands of dollars before 2023-01-03, dollars from then on. Use value_usd',
    shares_or_principal Nullable(Int64) COMMENT 'Number of shares, or principal amount for debt (see shares_or_principal_type)',
    shares_or_principal_type LowCardinality(String) COMMENT 'SH shares, PRN principal amount',
    put_call LowCardinality(String) COMMENT 'PUT or CALL for an option position, empty for the security itself',
    investment_discretion LowCardinality(String),
    other_manager String,
    voting_auth_sole Nullable(Int64),
    voting_auth_shared Nullable(Int64),
    voting_auth_none Nullable(Int64),
    filing_date Date32 COMMENT 'When EDGAR accepted the filing; from sec_edgar_13f_submissions',
    submission_type LowCardinality(String) COMMENT '13F-HR holdings report, 13F-NT notice (holdings reported by another manager), and their /A amendments',
    cik UInt32 COMMENT 'The filer''s Central Index Key; joins sec_edgar_companies.cik',
    period_of_report Nullable(Date32) COMMENT 'The quarter-end the holdings are as of',
    value_usd Nullable(Int64) COMMENT 'Market value in dollars throughout: value x 1000 for filings before 2023-01-03'
)
ENGINE = MergeTree
ORDER BY (cusip, filing_date, cik)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
