-- PLATEAU large retail and customer-attracting facilities: shopping centres, department stores,
-- big-box stores, with floor area, store floor area, opening year and key tenants.
--
-- The 大規模小売店舗等 survey of 35 municipalities (2026-11-28), and only for buildings that have
-- facility data: 42,348 buildings, one row each. Joins `plateau_buildings` on
-- (dataset_id, gml_id); a facility of several buildings has a row for each of them.
--
--     -- The biggest shops by store floor area, and when they opened.
--     SELECT name, city, total_store_floor_area, year_opened, key_tenants
--     FROM datasets.plateau_large_customer_facilities
--     WHERE total_store_floor_area > 0 ORDER BY total_store_floor_area DESC LIMIT 20
ATTACH TABLE datasets.plateau_large_customer_facilities UUID '362e6d87-4419-5b71-b33f-7d1bb876f088'
(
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
    class LowCardinality(String) COMMENT 'Kind of facility (区分)',
    class_code LowCardinality(String),
    name String COMMENT 'Facility name (名称)',
    capacity Nullable(Float64) COMMENT '収容人数',
    owner String COMMENT '設置者',
    total_floor_area Nullable(Float64) COMMENT '延床面積',
    total_floor_area_uom LowCardinality(String),
    total_store_floor_area Nullable(Float64) COMMENT 'Retail floor area (店舗面積)',
    total_store_floor_area_uom LowCardinality(String),
    inaugural_date Nullable(Date32) COMMENT '開設日',
    year_opened Nullable(Int16) COMMENT '開業年',
    year_closed Nullable(Int16) COMMENT '閉業年',
    key_tenants String COMMENT '主要テナント',
    urban_plan_type LowCardinality(String),
    urban_plan_type_code LowCardinality(String),
    area_classification_type LowCardinality(String),
    area_classification_type_code LowCardinality(String),
    districts_and_zones_type LowCardinality(String),
    districts_and_zones_type_code LowCardinality(String),
    land_use_type LowCardinality(String),
    land_use_type_code LowCardinality(String),
    reference String COMMENT '出典',
    note String COMMENT '備考',
    survey_year Nullable(Int16) COMMENT '調査年'
)
ENGINE = MergeTree
ORDER BY (dataset_id, gml_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
