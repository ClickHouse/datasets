-- CPC classification as printed on the publication.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_cpc_at_issue UUID '58de7a14-5c37-59d1-af6f-8af51e09c0a2'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    cpc_sequence UInt32,
    cpc_version_indicator Nullable(Date32),
    cpc_section LowCardinality(String),
    cpc_class LowCardinality(String),
    cpc_subclass LowCardinality(String),
    cpc_group String,
    cpc_type LowCardinality(String),
    cpc_action_date Nullable(Date32)
)
ENGINE = MergeTree
ORDER BY (pgpub_id, cpc_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'CPC classification as printed on the publication. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
