-- Attorneys and agents after disambiguation.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_attorney_disambiguated UUID 'b5f5be57-200e-5bd9-bc7c-e90f62e5d7a1'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    attorney_sequence UInt32,
    attorney_id String,
    disambig_attorney_name_first String,
    disambig_attorney_name_last String,
    disambig_attorney_organization String,
    attorney_country LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (patent_id, attorney_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Attorneys and agents after disambiguation. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
