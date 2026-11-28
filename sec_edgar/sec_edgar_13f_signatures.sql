-- The signature block of each Form 13F: the person signing for the manager.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_13f_signatures UUID 'c3a78411-f6a3-59cd-8289-e1d4728cfca6'
(
    unit LowCardinality(String) COMMENT 'The zip this row came from: ''2013q2'' to ''2023q4'' by quarter, then the filing window, ''01jun2026-31aug2026''',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    name String,
    title String,
    phone String,
    signature String,
    city String,
    state_or_country LowCardinality(String),
    signature_date Nullable(Date32)
)
ENGINE = MergeTree
ORDER BY (accession_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
