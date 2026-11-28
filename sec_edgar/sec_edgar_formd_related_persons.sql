-- The executive officers, directors and promoters of each Form D issuer, with the address given
-- on the form - usually the company's.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_formd_related_persons UUID '0604350d-b862-5d00-9f41-aeb0f07caebe'
(
    unit LowCardinality(String) COMMENT 'The quarterly zip this row came from: ''2026q1'' for 2026q1_d.zip',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    related_person_seq_key Nullable(Int64),
    first_name String,
    middle_name String,
    last_name String,
    street1 String,
    street2 String,
    city String,
    state_or_country LowCardinality(String),
    state_or_country_description LowCardinality(String),
    zipcode String,
    relationship_1 LowCardinality(String),
    relationship_2 LowCardinality(String),
    relationship_3 LowCardinality(String),
    relationship_clarification String
)
ENGINE = MergeTree
ORDER BY (accession_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
