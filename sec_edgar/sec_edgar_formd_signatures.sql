-- The signature block of each Form D.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_formd_signatures UUID 'e0986689-ad51-56ae-96ce-2f6821a24a5e'
(
    unit LowCardinality(String) COMMENT 'The quarterly zip this row came from: ''2026q1'' for 2026q1_d.zip',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    signature_seq_key Nullable(Int64),
    issuer_name String,
    signature_name String,
    name_of_signer String,
    signature_title String,
    signature_date Nullable(Date32)
)
ENGINE = MergeTree
ORDER BY (accession_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
