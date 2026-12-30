-- GM-SEUS supplement: 3.1 million panel rows as extracted from NAIP aerial imagery, with the date of
-- the image and the shape measures used for quality control.
--
-- 3,083,007 of these were kept in gmseus_panel_rows, so do not add the two tables. This one is for the
-- image dates and the quality measures, which the final table lacks.
ATTACH TABLE datasets.gmseus_naip_panel_rows UUID '12ec33c9-d532-5e8a-a5e2-bbc23e82200f'
(
    panel_id UInt32 COMMENT 'Unique in this table. It is NOT panel_id in gmseus_panel_rows',
    tmp_array_id UInt32 COMMENT 'Joins gmseus_naip_arrays only. It is NOT array_id in gmseus_arrays',
    native_id String COMMENT 'Id of the array in the source it was found through, or unknown',
    source LowCardinality(String),
    image_date Date COMMENT 'When the aerial photograph was taken',
    rows_before_qc UInt32 COMMENT 'Rows first extracted from the array, before quality control',
    area_m2 Float64 COMMENT 'Area seen from above',
    mount LowCardinality(String) COMMENT 'fixed_axis, single_axis or dual_axis',
    azimuth_deg Float64 COMMENT '90 to 270 degrees from north',
    short_edge_m Float64,
    long_edge_m Float64,
    length_ratio Float64 COMMENT 'long_edge_m / short_edge_m',
    perimeter_m Float64,
    perimeter_area_ratio Float64 COMMENT 'perimeter_m / area_m2, 1/m',
    compactness Float64 COMMENT 'Polsby-Popper, 4 pi area / perimeter^2; a circle is 1',
    bbox_area_ratio Float64 COMMENT 'area_m2 / the area of the north-aligned bounding box',
    failed_checks UInt8 COMMENT 'Quality checks failed, 0 or 1; rows that failed more were removed',
    version LowCardinality(String) COMMENT 'GM-SEUS release',
    longitude Float64 COMMENT 'Centre of the bounding box',
    latitude Float64 COMMENT 'Centre of the bounding box',
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((longitude + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((latitude + 90) / 360 * pi())) / 2 / pi()),
    -- WGS 84 longitude/latitude, rounded to 7 decimals (a centimetre). Outer rings are clockwise and
    -- holes counter-clockwise, so areaSpherical is positive.
    geometry MultiPolygon
)
ENGINE = MergeTree
-- A Morton curve over the Web Mercator position, as in the other spatial tables here, so a bounding
-- box reads a few contiguous ranges. No PARTITION BY: parts never merge across partitions.
ORDER BY mortonEncode(mercator_x, mercator_y)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
