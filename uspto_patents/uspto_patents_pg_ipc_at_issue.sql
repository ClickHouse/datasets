-- IPC classification of each publication.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_ipc_at_issue UUID '5c1c2ce4-6239-53be-9e66-21c845613f30'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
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
ORDER BY (pgpub_id, ipc_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'IPC classification of each publication. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
