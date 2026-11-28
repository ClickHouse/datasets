-- US Patent Classification at grant (retired for utility patents in 2015).
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_uspc_at_issue UUID '0de7dc8b-f471-5777-8db1-a09631d55b39'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    uspc_sequence UInt32,
    uspc_mainclass_id LowCardinality(String),
    uspc_mainclass_title LowCardinality(String),
    uspc_subclass_id String,
    uspc_subclass_title String
)
ENGINE = MergeTree
ORDER BY (patent_id, uspc_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'US Patent Classification at grant (retired for utility patents in 2015). PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
