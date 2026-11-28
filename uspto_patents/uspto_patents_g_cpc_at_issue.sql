-- CPC classification as printed on the patent at grant.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_cpc_at_issue UUID '3f72f5fa-b8de-5c6b-b961-632fbce111e5'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    cpc_sequence UInt32,
    cpc_version_indicator Nullable(Date32),
    cpc_section LowCardinality(String),
    cpc_class LowCardinality(String),
    cpc_subclass LowCardinality(String),
    cpc_group String,
    cpc_type LowCardinality(String) COMMENT 'inventional or additional',
    cpc_action_date Nullable(Date32)
)
ENGINE = MergeTree
ORDER BY (patent_id, cpc_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'CPC classification as printed on the patent at grant. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
