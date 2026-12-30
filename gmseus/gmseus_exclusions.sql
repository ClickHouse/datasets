-- GM-SEUS exclusions: 6,754 outlines from the source datasets that are NOT ground-mounted solar.
--
-- Two kinds: `rooftop`, solar panels on a building, and `commission_error`, things a source took for
-- solar panels and which are greenhouses, roads and so on. Neither list is complete.
ATTACH TABLE datasets.gmseus_exclusions UUID '90d31b52-2f89-513c-a668-ff13dd95a744'
(
    kind LowCardinality(String) COMMENT 'rooftop or commission_error',
    feature_id UInt32 COMMENT 'Unique within a kind',
    source LowCardinality(String) COMMENT 'The dataset the outline came from',
    version LowCardinality(String) COMMENT 'GM-SEUS release',
    longitude Float64 COMMENT 'Centre of the bounding box',
    latitude Float64 COMMENT 'Centre of the bounding box',
    -- WGS 84 longitude/latitude, rounded to 7 decimals (a centimetre). Outer rings are clockwise and
    -- holes counter-clockwise, so areaSpherical is positive.
    geometry MultiPolygon
)
ENGINE = MergeTree
ORDER BY (kind, feature_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
