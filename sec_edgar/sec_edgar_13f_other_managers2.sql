-- Other managers included in this report: the sequence numbers that
-- sec_edgar_13f_holdings.other_manager refers to, with who they are.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_13f_other_managers2 UUID 'ac79aa12-3ad2-5537-988a-6f7d6dcbdd61'
(
    unit LowCardinality(String) COMMENT 'The zip this row came from: ''2013q2'' to ''2023q4'' by quarter, then the filing window, ''01jun2026-31aug2026''',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    sequence_number Nullable(Int64),
    cik UInt32 COMMENT 'The other manager''s CIK, 0 when it gave none',
    form13f_file_number String,
    crd_number String,
    sec_file_number String,
    name String
)
ENGINE = MergeTree
ORDER BY (accession_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
