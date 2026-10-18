-- What the feature class and code on each place actually mean.
--
-- 685 rows, and the difference between a useful query and a wrong one. 'P' is a populated place
-- but 'PPLX' is a section of one and 'PPLH' is a place that no longer exists; counting cities
-- without reading this list counts neighbourhoods and ghost towns among them.
--
--     SELECT feature_code, name, description FROM datasets.geonames_feature_codes
--     WHERE feature_class = 'P' ORDER BY feature_code
--
-- The source ships one row per 'CLASS.CODE' plus a 'null' entry; the class and the code are
-- split out here so either can be joined or grouped on directly.
ATTACH TABLE datasets.geonames_feature_codes UUID '3e1b1a97-2d73-5e36-87f7-0e44779eabd5'
(
    feature_class LowCardinality(String),
    feature_code LowCardinality(String),
    name String,                                -- 'first-order administrative division'
    description String
)
ENGINE = MergeTree
-- No PARTITION BY. 685 rows.
ORDER BY (feature_class, feature_code)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
