-- Other managers reporting for this manager - listed on a 13F that reports none of its own
-- holdings, or only some of them.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_13f_other_managers UUID 'b24ddeb4-462b-5935-9121-e0c2252a8926'
(
    unit LowCardinality(String) COMMENT 'The zip this row came from: ''2013q2'' to ''2023q4'' by quarter, then the filing window, ''01jun2026-31aug2026''',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    other_manager_sk UInt64,
    cik UInt32 COMMENT 'The other manager''s CIK, 0 when it gave none',
    form13f_file_number String,
    crd_number String,
    sec_file_number String,
    name String
)
ENGINE = MergeTree
ORDER BY (accession_number, other_manager_sk)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
