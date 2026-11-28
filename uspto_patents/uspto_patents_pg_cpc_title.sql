-- Titles of CPC subclasses, groups and classes (the pre-grant releases copy).
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_cpc_title UUID '3ff3baf0-fd6f-5455-90b6-67a14a3b9b0d'
(
    cpc_subclass LowCardinality(String),
    cpc_subclass_title String,
    cpc_group String,
    cpc_group_title String,
    cpc_class LowCardinality(String),
    cpc_class_title String
)
ENGINE = MergeTree
ORDER BY (cpc_group)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Titles of CPC subclasses, groups and classes (the pre-grant releases copy). PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
