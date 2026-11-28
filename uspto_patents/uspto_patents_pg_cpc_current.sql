-- CPC classification of each publication as of the current master classification file.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_cpc_current UUID '7acd28f5-5db6-5da8-b624-5f9116e51b71'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    cpc_sequence UInt32,
    cpc_section LowCardinality(String),
    cpc_class LowCardinality(String),
    cpc_subclass LowCardinality(String),
    cpc_group String,
    cpc_type LowCardinality(String),
    cpc_version_indicator Nullable(Date32)
)
ENGINE = MergeTree
ORDER BY (pgpub_id, cpc_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'CPC classification of each publication as of the current master classification file. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
