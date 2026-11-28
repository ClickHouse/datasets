-- US Patent Classification of each publication.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_uspc_at_issue UUID 'b4c2c878-bcd4-5c6b-adbe-f7f0ddf78b79'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    uspc_sequence UInt32,
    uspc_mainclass_id LowCardinality(String),
    uspc_mainclass_title LowCardinality(String),
    uspc_subclass_id String,
    uspc_subclass_title String
)
ENGINE = MergeTree
ORDER BY (pgpub_id, uspc_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'US Patent Classification of each publication. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
