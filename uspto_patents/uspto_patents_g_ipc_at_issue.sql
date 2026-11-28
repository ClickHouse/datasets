-- IPC classification at grant.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_ipc_at_issue UUID '98971594-c8f0-5274-a758-26f477fc203d'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    ipc_sequence UInt32,
    classification_level LowCardinality(String),
    section LowCardinality(String),
    ipc_class LowCardinality(String),
    subclass LowCardinality(String),
    main_group LowCardinality(String),
    subgroup String,
    classification_value LowCardinality(String),
    classification_status LowCardinality(String),
    classification_data_source LowCardinality(String),
    action_date Nullable(Date32),
    ipc_version_indicator Nullable(Date32)
)
ENGINE = MergeTree
ORDER BY (patent_id, ipc_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'IPC classification at grant. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
