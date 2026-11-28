-- Holdings of shares reported without a transaction: the whole of a Form 3, and the
-- holdings lines of Forms 4 and 5 (shares held by a trust or a spouse, say).
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_insider_nonderiv_holdings UUID 'f7dd87d4-8f95-55d9-817c-e46aed877211'
(
    unit LowCardinality(String) COMMENT 'The quarterly zip this row came from, as the SEC names it: ''2026q1'' for 2026q1_form345.zip',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    nonderiv_holding_sk UInt64,
    security_title String,
    security_title_fn String,
    trans_form_type LowCardinality(String),
    trans_form_type_fn String,
    shares_owned_following Nullable(Float64) COMMENT 'Holding after the transaction, as reported',
    shares_owned_following_fn String,
    value_owned_following Nullable(Float64),
    value_owned_following_fn String,
    direct_indirect_ownership LowCardinality(String) COMMENT 'D held directly, I indirectly (by a trust, a spouse, a fund - see nature_of_ownership)',
    direct_indirect_ownership_fn String,
    nature_of_ownership String,
    nature_of_ownership_fn String,
    filing_date Date32 COMMENT 'When EDGAR accepted the filing; from sec_edgar_insider_submissions',
    document_type LowCardinality(String) COMMENT 'Form 3 (initial holdings), 4 (a change), 5 (annual catch-up), or an amendment of one: 3/A, 4/A, 5/A',
    issuer_cik UInt32 COMMENT 'The company whose securities these are; joins sec_edgar_companies.cik',
    issuer_trading_symbol String COMMENT 'The ticker as the filer typed it - not validated, and stale after a ticker change'
)
ENGINE = MergeTree
ORDER BY (issuer_cik, filing_date, accession_number, nonderiv_holding_sk)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
