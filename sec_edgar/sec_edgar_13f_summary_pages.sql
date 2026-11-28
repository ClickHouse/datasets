-- The summary page of each Form 13F: how many positions and what total value the manager
-- declared. table_value_total is in the same units as sec_edgar_13f_holdings.value - thousands of
-- dollars before 2023-01-03, dollars after.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_13f_summary_pages UUID 'b69462d8-adfd-5c8b-9c2a-9789c635798a'
(
    unit LowCardinality(String) COMMENT 'The zip this row came from: ''2013q2'' to ''2023q4'' by quarter, then the filing window, ''01jun2026-31aug2026''',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    other_included_managers_count Nullable(Int64),
    table_entry_total Nullable(Int64),
    table_value_total Nullable(Int64),
    is_confidential_omitted Nullable(Bool)
)
ENGINE = MergeTree
ORDER BY (accession_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
