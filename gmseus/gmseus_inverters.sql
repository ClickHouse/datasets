-- GM-SEUS inverters: 11,223 inverter locations at 944 solar projects.
--
-- Far from complete: they come from OpenStreetMap, a pilot study in Texas and hand digitising in
-- Michigan, so a count by state measures the mapping and not the equipment.
ATTACH TABLE datasets.gmseus_inverters UUID '5d84a5b7-58c4-57fe-b318-c09531b2e0f6'
(
    inverter_id UInt32 COMMENT 'Unique within a release; not stable between releases',
    project_id UInt32 COMMENT 'The nearest project within 40 m',
    source LowCardinality(String) COMMENT 'OSM, PanelSeg or GMSEUSdigInverters_v3_0',
    inverter_type LowCardinality(String) COMMENT 'central, string or unknown',
    version LowCardinality(String) COMMENT 'GM-SEUS release',
    longitude Float64,
    latitude Float64
)
ENGINE = MergeTree
ORDER BY (project_id, inverter_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
