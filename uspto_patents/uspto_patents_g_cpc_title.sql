-- Titles of CPC subclasses, groups and classes.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_cpc_title UUID '8f006433-1be3-580a-9908-da0ef0af0b03'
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
COMMENT 'Titles of CPC subclasses, groups and classes. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
