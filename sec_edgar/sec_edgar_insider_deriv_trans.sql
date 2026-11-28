-- Table II of Forms 4 and 5: options, warrants, restricted stock units and convertibles - granted,
-- exercised, converted or expiring. One row per transaction line, with the security underlying
-- the derivative.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_insider_deriv_trans UUID 'a875d0f2-1925-5670-bf6e-2eeec7bed8a9'
(
    unit LowCardinality(String) COMMENT 'The quarterly zip this row came from, as the SEC names it: ''2026q1'' for 2026q1_form345.zip',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    deriv_trans_sk UInt64,
    security_title String,
    security_title_fn String,
    trans_date Nullable(Date32),
    trans_date_fn String,
    deemed_execution_date Nullable(Date32),
    deemed_execution_date_fn String,
    trans_form_type LowCardinality(String),
    trans_code LowCardinality(String) COMMENT 'P open-market purchase, S open-market sale, A grant or award, M option exercise, F tax withholding, G gift, D disposition to the issuer, J other - the full list is on Form 4',
    equity_swap_involved Nullable(Bool),
    equity_swap_involved_fn String,
    trans_timeliness LowCardinality(String),
    trans_timeliness_fn String,
    trans_shares Nullable(Float64) COMMENT 'Shares (or units) in the transaction',
    trans_shares_fn String,
    trans_price_per_share Nullable(Float64) COMMENT 'Price per share in dollars; 0 for grants and gifts',
    trans_price_per_share_fn String,
    trans_acquired_disposed LowCardinality(String) COMMENT 'A acquired, D disposed of',
    trans_acquired_disposed_fn String,
    trans_total_value Nullable(Float64),
    trans_total_value_fn String,
    conv_exercise_price Nullable(Float64),
    conv_exercise_price_fn String,
    exercise_date Nullable(Date32),
    exercise_date_fn String,
    expiration_date Nullable(Date32),
    expiration_date_fn String,
    underlying_security_title String,
    underlying_security_title_fn String,
    underlying_shares Nullable(Float64),
    underlying_shares_fn String,
    underlying_value Nullable(Float64),
    underlying_value_fn String,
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
ORDER BY (issuer_cik, filing_date, accession_number, deriv_trans_sk)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
