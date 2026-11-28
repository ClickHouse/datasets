-- One row per Form 3, 4 or 5 (or amendment): who the issuer is, when it was filed, which form.
--
-- Insiders - directors, officers and holders of more than ten per cent of a class of a company's
-- equity - must report their holdings when they become insiders (Form 3), every change within
-- two business days (Form 4), and anything that escaped both once a year (Form 5). The SEC
-- extracts the XML of every such filing into quarterly data sets; this is their SUBMISSION table,
-- 2006 to the present. The people are in sec_edgar_insider_owners, the trades in
-- sec_edgar_insider_nonderiv_trans and sec_edgar_insider_deriv_trans.
--
-- A quarter of the data set holds the filings EDGAR accepted in that quarter.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_insider_submissions UUID '39e5d9f4-29fd-50fa-a3e7-8de882589425'
(
    unit LowCardinality(String) COMMENT 'The quarterly zip this row came from, as the SEC names it: ''2026q1'' for 2026q1_form345.zip',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    filing_date Date32 COMMENT 'When EDGAR accepted the filing',
    period_of_report Nullable(Date32) COMMENT 'The quarter-end the holdings are as of',
    date_of_orig_sub Nullable(Date32),
    no_securities_owned Nullable(Bool),
    not_subject_sec16 Nullable(Bool),
    form3_holdings_reported Nullable(Bool),
    form4_trans_reported Nullable(Bool),
    document_type LowCardinality(String) COMMENT 'Form 3 (initial holdings), 4 (a change), 5 (annual catch-up), or an amendment of one: 3/A, 4/A, 5/A',
    issuer_cik UInt32 COMMENT 'The company whose securities these are; joins sec_edgar_companies.cik',
    issuer_name String,
    issuer_trading_symbol String COMMENT 'The ticker as the filer typed it - not validated, and stale after a ticker change',
    remarks String,
    aff10b5one Nullable(Bool)
)
ENGINE = MergeTree
ORDER BY (issuer_cik, filing_date, accession_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
