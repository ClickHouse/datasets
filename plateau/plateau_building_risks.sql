-- PLATEAU disaster risk: every building inside a designated flood, tsunami, storm-surge, inland
-- flood, landslide or reservoir-failure zone, with the expected depth or zone type.
--
-- PLATEAU attaches the government's hazard maps to the buildings they cover. FLATEAU keeps six
-- tables, one per hazard; they share nearly all their columns, so here they are one table and
-- `hazard` says which:
--
--     flooding            river flooding (洪水浸水想定区域): depth, duration, scale, by river
--     tsunami             tsunami inundation (津波浸水想定): depth
--     high_tide           storm surge (高潮浸水想定区域): depth
--     inland_flooding     inland water, drains overwhelmed (内水浸水想定区域): depth
--     land_slide          sediment-disaster zones (土砂災害警戒区域): zone type, no depth
--     reservoir_flooding  irrigation-pond failure (ため池浸水想定区域): depth
--
-- A building is here only if it is in a zone, and can be here many times: once per river, per
-- scenario (`scale`: the planned-for flood L1 or the maximum assumed L2) and per hazard. Count
-- buildings with uniqExact(dataset_id, gml_id), not count().
--
--     -- Buildings in the maximum-scale river-flood zone with water expected above 3 m - above
--     -- the first floor - by city.
--     SELECT city, uniqExact(dataset_id, gml_id) AS buildings
--     FROM datasets.plateau_building_risks
--     WHERE hazard = 'flooding' AND scale_code = '2' AND depth >= 3
--     GROUP BY city ORDER BY buildings DESC LIMIT 20
--
-- A municipality without a file for a hazard has no rows for it, which means either that it has
-- no such zone or that PLATEAU did not attach that map - `plateau_datasets.risk_rows` and the
-- hazard maps themselves are the way to tell, not this table.
ATTACH TABLE datasets.plateau_building_risks UUID '329ad3d2-6908-5c78-aaf6-61030f4e0501'
(
    hazard LowCardinality(String) COMMENT 'flooding, tsunami, high_tide, inland_flooding, land_slide or reservoir_flooding',
    dataset_id LowCardinality(String),
    fiscal_year UInt16,
    source_filename LowCardinality(String),
    gml_id String,
    building_id String,
    branch_id Nullable(Int32),
    prefecture LowCardinality(String),
    prefecture_code LowCardinality(String),
    city LowCardinality(String),
    city_code LowCardinality(String),
    -- The river, coast or zone: the designated river's name for flooding (指定河川名称), the type
    -- of slope movement for land_slide (debris flow, slope collapse, landslide).
    description LowCardinality(String),
    description_code LowCardinality(String),
    rank LowCardinality(String) COMMENT 'Depth band, e.g. 0.5m未満 (below 0.5 m) (浸水ランク)',
    rank_code Nullable(Int8),
    rank_org LowCardinality(String) COMMENT 'The municipality''s own depth band (浸水ランク（独自）)',
    rank_org_code Nullable(Int8),
    depth Nullable(Float64) COMMENT 'Expected inundation depth (浸水深)',
    depth_uom LowCardinality(String),
    -- flooding only
    admin_type LowCardinality(String) COMMENT 'Who designated the zone: 国 (state), 都道府県 (prefecture), 国及び県 (both) or 市 (city)',
    admin_type_code LowCardinality(String),
    scale LowCardinality(String) COMMENT 'L1 (計画規模, planned) or L2 (想定最大規模, maximum assumed)',
    scale_code LowCardinality(String),
    duration Nullable(Float64) COMMENT 'How long the water stays (継続時間)',
    duration_uom LowCardinality(String),
    -- land_slide only: warning zone (警戒区域) or special warning zone (特別警戒区域), designated
    -- or not yet.
    area_type LowCardinality(String),
    area_type_code Nullable(Int8)
)
ENGINE = MergeTree
ORDER BY (hazard, dataset_id, gml_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
