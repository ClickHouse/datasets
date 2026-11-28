-- Non-inventor applicants as written on the patent (2005 onwards).
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_applicant_not_disambiguated UUID '4727a9f0-6559-5186-afb3-7ba4fdaf3454'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    applicant_sequence UInt32,
    raw_applicant_name_first String,
    raw_applicant_name_last String,
    raw_applicant_organization String,
    applicant_type LowCardinality(String),
    applicant_designation LowCardinality(String),
    applicant_authority LowCardinality(String),
    rawlocation_id String COMMENT 'Joins uspto_patents_g_location_not_disambiguated'
)
ENGINE = MergeTree
ORDER BY (patent_id, applicant_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Non-inventor applicants as written on the patent (2005 onwards). PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
