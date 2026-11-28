-- One row per Form 13F: the institutional investment manager, the quarter it reports on, and
-- whether it is a holdings report or a notice.
--
-- Every manager with discretion over $100 million or more of US-listed equities files a 13F
-- within 45 days of each quarter end, listing what it held. The SEC extracts the XML of every
-- filing since the format became mandatory in May 2013 into data sets - quarterly until 2023,
-- then by three-month filing window. This is their SUBMISSION table; the positions are in
-- sec_edgar_13f_holdings.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_13f_submissions UUID '9e713292-edc9-53a1-8a7d-740bf04ec434'
(
    unit LowCardinality(String) COMMENT 'The zip this row came from: ''2013q2'' to ''2023q4'' by quarter, then the filing window, ''01jun2026-31aug2026''',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    filing_date Date32 COMMENT 'When EDGAR accepted the filing',
    submission_type LowCardinality(String) COMMENT '13F-HR holdings report, 13F-NT notice (holdings reported by another manager), and their /A amendments',
    cik UInt32 COMMENT 'The filer''s Central Index Key; joins sec_edgar_companies.cik',
    period_of_report Nullable(Date32) COMMENT 'The quarter-end the holdings are as of'
)
ENGINE = MergeTree
ORDER BY (cik, filing_date, accession_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
