-- PLATEAU data quality: for each building, what its geometry and attributes were made from.
--
-- One row per building in `plateau_buildings`, joined on (dataset_id, gml_id). The map scale the
-- footprint was digitised at, the source material of the geometry and the attributes, and the
-- level of detail of the model - which says, for instance, whether a height came from a laser
-- point cloud or was assumed from a storey count.
--
--     -- Where the heights come from.
--     SELECT lod1_height_type, count() FROM datasets.plateau_building_data_quality
--     GROUP BY lod1_height_type ORDER BY count() DESC
--
-- The *_desc columns can hold several sources, separated by ';', with their codes in the same
-- order in the matching _code column.
ATTACH TABLE datasets.plateau_building_data_quality UUID 'c197f8aa-9552-5d0f-a7dd-d9726fcc6b9d'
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
    src_scale LowCardinality(String) COMMENT 'Map scale of the LOD0 footprint, e.g. 地図情報レベル2500 (LOD0地図情報レベル)',
    src_scale_code LowCardinality(String),
    geometry_src_desc LowCardinality(String) COMMENT 'Source material of the footprint (LOD0幾何オブジェクト原典資料)',
    geometry_src_desc_code LowCardinality(String),
    thematic_src_desc LowCardinality(String) COMMENT 'Source of the attributes (主題属性原典資料)',
    thematic_src_desc_code LowCardinality(String),
    appearance_src_desc LowCardinality(String) COMMENT 'Source of the LOD2 textures (LOD2アピアランス原典資料)',
    appearance_src_desc_code LowCardinality(String),
    lod_type LowCardinality(String) COMMENT 'Detailed level of detail, e.g. 2.0 (詳細LOD)',
    lod1_height_type LowCardinality(String) COMMENT 'The height the LOD1 block was extruded to, e.g. 点群から取得_中央値 (median of the point cloud)',
    lod1_height_type_code LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (dataset_id, gml_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
