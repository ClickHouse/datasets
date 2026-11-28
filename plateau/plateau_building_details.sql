-- PLATEAU urban-planning survey attributes, one row per building: floor area, structure, zoning,
-- detailed use by floor, vacancy.
--
-- This is the 建築物に関する基礎的な情報 (basic building information) of the municipalities'
-- urban-planning basic surveys, attached to the PLATEAU models. It has a row for every building
-- in `plateau_buildings` and joins it on (dataset_id, gml_id); but what is filled in varies by
-- municipality far more than the footprint table does - a column can be complete in one city
-- and NULL throughout the next, and `survey_year` says when the city surveyed it, which can be
-- years before the model's `fiscal_year`.
--
--     -- What Japanese buildings are built of: structure type by share of buildings.
--     SELECT building_structure_type, count() AS buildings,
--            round(count() / sum(count()) OVER () * 100, 1) AS pct
--     FROM datasets.plateau_building_details WHERE building_structure_type != ''
--     GROUP BY building_structure_type ORDER BY buildings DESC
--
-- Codes are municipality-defined where the column says `org`: `building_structure_org_type`,
-- `org_usage`, `major_usage` and the `detail_usage` columns use each city's own code list, so the
-- code means different things in different cities - compare the text, or the standard-coded
-- columns (`building_structure_type`, `fireproof_structure_type`, the zoning ones).
--
-- "Null" in quotes is literal text in the source, distinct from an empty value; it is kept.
-- Column names are FLATEAU's, including its misspelling `serial_number_of_building_certicication`.
ATTACH TABLE datasets.plateau_building_details UUID '7b765ec6-1954-5429-b5e8-dd4f9e131de0'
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
    serial_number_of_building_certicication String COMMENT 'Building-confirmation application number (建築確認申請番号)',
    site_area Nullable(Float64) COMMENT '敷地面積',
    site_area_uom LowCardinality(String),
    total_floor_area Nullable(Float64) COMMENT '延床面積',
    total_floor_area_uom LowCardinality(String),
    building_footprint_area Nullable(Float64) COMMENT 'Area inside the walls (建築面積)',
    building_footprint_area_uom LowCardinality(String),
    building_roof_edge_area Nullable(Float64) COMMENT 'Area of the roof outline (図形面積)',
    building_roof_edge_area_uom LowCardinality(String),
    development_area Nullable(Float64) COMMENT '開発面積',
    development_area_uom LowCardinality(String),
    building_structure_type LowCardinality(String) COMMENT 'Standard code list, e.g. 木造・土蔵造 (wood) (構造種別)',
    building_structure_type_code LowCardinality(String),
    building_structure_org_type LowCardinality(String) COMMENT 'The municipality''s own code list (構造種別（独自）)',
    building_structure_org_type_code LowCardinality(String),
    fireproof_structure_type LowCardinality(String) COMMENT '耐火構造種別',
    fireproof_structure_type_code LowCardinality(String),
    implementing_body LowCardinality(String) COMMENT '事業主体',
    urban_plan_type LowCardinality(String) COMMENT '都市計画区域',
    urban_plan_type_code LowCardinality(String),
    area_classification_type LowCardinality(String) COMMENT 'e.g. 市街化区域 (urbanisation promotion area) (区域区分)',
    area_classification_type_code LowCardinality(String),
    districts_and_zones_type LowCardinality(String) COMMENT 'Use zone, e.g. 第1種低層住居専用地域 (地域地区)',
    districts_and_zones_type_code LowCardinality(String),
    land_use_type LowCardinality(String) COMMENT '土地利用区分',
    land_use_type_code LowCardinality(String),
    major_usage LowCardinality(String) COMMENT '建物利用現況（大分類）',
    major_usage_code LowCardinality(String),
    major_usage2 LowCardinality(String),
    major_usage2_code LowCardinality(String),
    org_usage LowCardinality(String) COMMENT '建物利用現況（中分類）',
    org_usage_code LowCardinality(String),
    org_usage2 LowCardinality(String) COMMENT '建物利用現況（小分類）',
    org_usage2_code LowCardinality(String),
    detail_usage LowCardinality(String) COMMENT '建物利用現況（詳細分類）',
    detail_usage_code LowCardinality(String),
    detail_usage2 LowCardinality(String),
    detail_usage2_code LowCardinality(String),
    detail_usage3 LowCardinality(String),
    detail_usage3_code LowCardinality(String),
    ground_floor_usage LowCardinality(String) COMMENT '1階用途',
    ground_floor_usage_code LowCardinality(String),
    second_floor_usage LowCardinality(String) COMMENT '2階（以上）用途',
    second_floor_usage_code LowCardinality(String),
    third_floor_usage LowCardinality(String) COMMENT '3階（以上）用途',
    third_floor_usage_code LowCardinality(String),
    basement_usage LowCardinality(String) COMMENT '地下用途',
    basement_usage_code LowCardinality(String),
    basement_first_usage LowCardinality(String),
    basement_first_usage_code LowCardinality(String),
    basement_second_usage LowCardinality(String),
    basement_second_usage_code LowCardinality(String),
    vacancy LowCardinality(String) COMMENT 'Vacant-house category (空き家区分)',
    vacancy_code LowCardinality(String),
    building_coverage_rate Nullable(Float64) COMMENT 'Footprint over site area (建蔽率)',
    floor_area_rate Nullable(Float64) COMMENT 'Floor area over site area (容積率)',
    specified_building_coverage_rate Nullable(Float64) COMMENT 'The zoning limit (指定建蔽率)',
    specified_floor_area_rate Nullable(Float64) COMMENT 'The zoning limit (指定容積率)',
    standard_floor_area_rate Nullable(Float64) COMMENT '基準容積率',
    building_height Nullable(Float64) COMMENT 'Surveyed height (建築物の高さ); compare measured_height in plateau_buildings',
    building_height_uom LowCardinality(String),
    eave_height Nullable(Float64) COMMENT '軒の高さ',
    eave_height_uom LowCardinality(String),
    note String COMMENT '備考',
    survey_year Nullable(Int16) COMMENT 'Year of the urban-planning survey (調査年)'
)
ENGINE = MergeTree
ORDER BY (dataset_id, gml_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
