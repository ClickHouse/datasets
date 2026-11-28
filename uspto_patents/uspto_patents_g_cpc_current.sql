-- CPC classification as of the current master classification file - reclassified back to 1976.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_cpc_current UUID '292b54db-f030-59aa-a8b4-a8e393e83200'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    cpc_sequence UInt32,
    cpc_section LowCardinality(String),
    cpc_class LowCardinality(String),
    cpc_subclass LowCardinality(String),
    cpc_group String,
    cpc_type LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (patent_id, cpc_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'CPC classification as of the current master classification file - reclassified back to 1976. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
