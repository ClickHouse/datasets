-- PLATEAU: 29 million Japanese buildings from the government's 3D city models, with footprint,
-- height, storeys, use, construction year and address.
--
-- Project PLATEAU is the Ministry of Land, Infrastructure, Transport and Tourism's programme of
-- open 3D city models, surveyed municipality by municipality since 2020. Each building is a
-- CityGML feature; Pacific Spatial Solutions' FLATEAU v2 flattens the footprint (LOD0) and its
-- attributes into one fixed schema, and this is that table for every municipality at once.
--
--     -- How tall Japanese cities are: the median building height and the share over 31 m,
--     -- the old building-standards height limit.
--     SELECT city, count() AS buildings, round(median(measured_height), 1) AS median_m,
--            round(countIf(measured_height > 31) / count() * 100, 2) AS pct_over_31m
--     FROM datasets.plateau_buildings WHERE measured_height > 0
--     GROUP BY city HAVING buildings > 100000 ORDER BY median_m DESC LIMIT 10
--
-- Coverage is the municipalities PLATEAU has surveyed, not Japan. 303 of Japan's ~1,720
-- municipalities, in 45 of 47 prefectures (none in Yamagata or Fukui), weighted to the big
-- cities: every Tokyo ward, Yokohama, Osaka, Nagoya, Sapporo. `plateau_datasets` lists them. A count over this table is a
-- count over those places.
--
-- One dataset per municipality, and each is a survey of one fiscal year, 2020 to 2025; a
-- municipality re-surveyed later appears once, at its latest. So the table is not a snapshot of
-- one date - compare `fiscal_year` before comparing two cities.
--
-- 1.7 MILLION ROWS ARE A SECOND COPY OF A BUILDING. PLATEAU delivers a mesh tile on a municipal
-- border with every municipality it touches, so a building near a border is in each of their
-- datasets with the same `gml_id`. In the 2025 surveys of Tokyo's wards and Tama cities that is
-- a lot: Nakano and Suginami share 41,134 buildings, Adachi and Katsushika 40,732. 29,290,201
-- rows hold 27,580,815 distinct buildings (2026-11-28). `gml_id` is unique within a
-- `dataset_id`, not across them; for one row per physical building use `LIMIT 1 BY gml_id`,
-- and to count buildings in Tokyo use uniqExact(gml_id), not count().
--
-- Attributes are as complete as the municipality's survey. `measured_height` is set for 93% of
-- buildings (it comes from aerial laser or photogrammetry); `storeys_above_ground` for 54% and
-- `year_of_construction` for 18%, as the city's urban-planning survey recorded them. `usage` is
-- empty for 4.0 million and 不明 (unknown, code 461) for another 6.7 million. Group by `city`
-- before averaging anything.
--
-- The text is Japanese, as in the source: `usage` is 住宅 (house), 共同住宅 (apartment
-- building), 商業施設 (commercial) and so on, and every such column has a `_code` beside it from
-- PLATEAU's code lists, which is the stable thing to filter on.
ATTACH TABLE datasets.plateau_buildings UUID 'd433a9d8-5e7c-50d1-a49a-1a7ca5d7db07'
(
    -- The PLATEAU dataset: 'plateau-14100-yokohama-shi-2024' is Yokohama, JIS code 14100, fiscal
    -- year 2024. Joins `plateau_datasets` and, with `gml_id`, every other plateau_ table.
    dataset_id LowCardinality(String),
    fiscal_year UInt16 COMMENT 'The Japanese fiscal year of the survey, April to March',
    source_filename LowCardinality(String) COMMENT 'The CityGML file: a mesh code, then bldg, CRS and op',
    gml_id String COMMENT 'PLATEAU gml:id; unique within a dataset_id, not across them',
    building_id String COMMENT 'The municipality''s building ID, e.g. 14100-bldg-123456 (建物ID)',
    branch_id Nullable(Int32) COMMENT 'Branch number for sheds and annexes of a main building (建物ID枝番)',
    prefecture LowCardinality(String) COMMENT 'Prefecture name, e.g. 神奈川県',
    prefecture_code LowCardinality(String) COMMENT 'Two-digit JIS prefecture code',
    city LowCardinality(String) COMMENT 'Municipality name with its prefecture, e.g. 神奈川県横浜市西区',
    city_code LowCardinality(String) COMMENT 'Five-digit JIS municipality code; a ward has its own',
    gml_description String COMMENT 'Summary of the building (gml:description, 概要)',
    gml_name String COMMENT 'Building name where it has one (名称)',
    -- Date the feature was created in the source. The source writes 0001-01-01 as a placeholder;
    -- that, and anything else before 1900, is NULL here.
    creation_date Nullable(Date32),
    termination_date Nullable(Date32) COMMENT 'Date the feature was retired (データ削除日)',
    class LowCardinality(String) COMMENT 'bldg:class, e.g. 普通建物 (ordinary), 堅ろう建物 (sturdy) (区分)',
    class_code LowCardinality(String),
    usage LowCardinality(String) COMMENT 'bldg:usage, e.g. 住宅, 共同住宅, 商業施設, 不明 (用途)',
    usage_code LowCardinality(String),
    year_of_construction Nullable(Int16) COMMENT 'Year built (建築年)',
    year_of_demolition Nullable(Int16) COMMENT 'Year demolished (解体年)',
    roof_type LowCardinality(String) COMMENT 'Roof type (屋根の種別)',
    roof_type_code LowCardinality(String),
    measured_height Nullable(Float32) COMMENT 'Measured height in measured_height_uom, metres (計測高さ)',
    measured_height_uom LowCardinality(String),
    storeys_above_ground Nullable(Int16) COMMENT '地上階数',
    storeys_below_ground Nullable(Int16) COMMENT '地下階数',
    address String COMMENT 'Address where the source has one (住所)',
    real_estate_id_of_building String COMMENT '不動産ID of the building (建築物不動産ID)',
    number_of_building_unit_ownership Nullable(Int32) COMMENT 'Number of condominium units (区分所有数)',
    real_estate_id_of_building_unit_ownership String COMMENT '区分不動産ID',
    number_of_real_estate_id_of_land Nullable(Int32) COMMENT '土地不動産ID数',
    real_estate_id_of_land String COMMENT '不動産ID of the land under it (土地不動産ID)',
    matching_score LowCardinality(String) COMMENT 'Score of the real-estate-ID match (マッチングスコア)',
    -- Computed by FLATEAU from the geometry, not surveyed: the footprint area in square metres,
    -- its bounds in degrees, and the lowest and highest point of the 3D model, whose difference is
    -- cal_height_m.
    cal_area_m2 Nullable(Float64),
    cal_xmin Nullable(Float64),
    cal_xmax Nullable(Float64),
    cal_ymin Nullable(Float64),
    cal_ymax Nullable(Float64),
    cal_zmin_m Nullable(Float32),
    cal_zmax_m Nullable(Float32),
    cal_height_m Nullable(Float32),
    -- The footprint, longitude/latitude in JGD2011 (EPSG:6668), which agrees with WGS 84 to well
    -- under a metre. An array of parts, each an array of rings, the first the outside and any
    -- others holes. All but 426 buildings are one part, so the outline is `footprint[1][1]`.
    footprint MultiPolygon,
    -- The centroid of the footprint, from FLATEAU's centroid table. What the sort key is built from
    -- and what a query filtering by area should use.
    lon Float64,
    lat Float64,
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * ((1 / 2) - ((log(tan(((least(greatest(lat, -85.0511), 85.0511) + 90) / 360) * pi())) / pi()) / 2)),
    INDEX idx_x mercator_x TYPE minmax,
    INDEX idx_y mercator_y TYPE minmax
)
ENGINE = MergeTree
-- No PARTITION BY, as everywhere in this collection. Morton order on the web-mercator position,
-- as every other footprint table here: neighbours on the ground are neighbours on disk, so a
-- bounding box reads a few contiguous granules.
ORDER BY mortonEncode(mercator_x, mercator_y)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
