-- The cover page of each Form 13F: the manager's name and address, the report type, and
-- whether this is an amendment and of which kind (a restatement replaces the report; new holdings
-- add to it).
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_13f_coverpages UUID 'dea5fbcf-a764-5098-85ba-2f06ffe81558'
(
    unit LowCardinality(String) COMMENT 'The zip this row came from: ''2013q2'' to ''2023q4'' by quarter, then the filing window, ''01jun2026-31aug2026''',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    report_calendar_or_quarter Nullable(Date32),
    is_amendment Nullable(Bool),
    amendment_no Nullable(Int64),
    amendment_type LowCardinality(String),
    conf_denied_expired Nullable(Bool),
    date_denied_expired Nullable(Date32),
    date_reported Nullable(Date32),
    reason_for_non_confidentiality String,
    filing_manager_name String,
    filing_manager_street1 String,
    filing_manager_street2 String,
    filing_manager_city String,
    filing_manager_state_or_country LowCardinality(String),
    filing_manager_zipcode String,
    report_type LowCardinality(String),
    form13f_file_number String,
    crd_number String,
    sec_file_number String,
    provide_info_for_instruction5 Nullable(Bool),
    additional_information String
)
ENGINE = MergeTree
ORDER BY (accession_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
