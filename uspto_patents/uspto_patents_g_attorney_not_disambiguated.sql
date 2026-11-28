-- Attorneys and agents as written on the patent.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_attorney_not_disambiguated UUID 'b7a87927-750c-593d-b372-8f3afd7fc700'
(
    attorney_id String,
    attorney_sequence UInt32,
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    raw_attorney_name_first String,
    raw_attorney_name_last String,
    raw_attorney_organization String,
    attorney_country LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (patent_id, attorney_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Attorneys and agents as written on the patent. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
