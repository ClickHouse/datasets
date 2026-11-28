-- Brokers, dealers and finders paid a sales commission on a Form D offering, and the states in
-- which they solicited.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_formd_recipients UUID 'd8aef804-b70b-5557-906e-81bcae854ff0'
(
    unit LowCardinality(String) COMMENT 'The quarterly zip this row came from: ''2026q1'' for 2026q1_d.zip',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    recipient_seq_key Nullable(Int64),
    recipient_name String,
    recipient_crd_number String,
    associated_bd_name String,
    associated_bd_crd_number String,
    street1 String,
    street2 String,
    city String,
    state_or_country LowCardinality(String),
    state_or_country_description LowCardinality(String),
    zipcode String,
    states_or_value_list String,
    descriptions_list String,
    foreign_solicitation Nullable(Bool)
)
ENGINE = MergeTree
ORDER BY (accession_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
