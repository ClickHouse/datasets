-- Non-inventor applicants as written on the application.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_applicant_not_disambiguated UUID '3569ea7c-5c47-5285-af84-1963f56fd3ed'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    applicant_sequence UInt32,
    raw_applicant_name_first String,
    raw_applicant_name_last String,
    raw_applicant_organization String,
    applicant_type LowCardinality(String),
    applicant_designation LowCardinality(String),
    applicant_authority LowCardinality(String),
    rawlocation_id String
)
ENGINE = MergeTree
ORDER BY (pgpub_id, applicant_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Non-inventor applicants as written on the application. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
