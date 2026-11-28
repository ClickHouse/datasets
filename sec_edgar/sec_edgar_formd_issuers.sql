-- The issuers of each Form D: the company or fund raising money, its address, its kind of
-- entity, and the names it has gone by. One row per issuer; a filing can have several.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_formd_issuers UUID 'f719e74f-ed18-5cb3-9c38-b9be25218bf4'
(
    unit LowCardinality(String) COMMENT 'The quarterly zip this row came from: ''2026q1'' for 2026q1_d.zip',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    is_primary_issuer Nullable(Bool),
    issuer_seq_key Nullable(Int64),
    cik UInt32 COMMENT 'The issuer''s CIK; joins sec_edgar_companies.cik',
    entity_name String,
    street1 String,
    street2 String,
    city String,
    state_or_country LowCardinality(String),
    state_or_country_description LowCardinality(String),
    zipcode String,
    phone String,
    jurisdiction_of_inc LowCardinality(String),
    issuer_previous_name_1 String,
    issuer_previous_name_2 String,
    issuer_previous_name_3 String,
    edgar_previous_name_1 String,
    edgar_previous_name_2 String,
    edgar_previous_name_3 String,
    entity_type LowCardinality(String),
    entity_type_other_desc String,
    year_of_inc_timespan_choice LowCardinality(String),
    year_of_inc_value_entered String
)
ENGINE = MergeTree
ORDER BY (cik, accession_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
