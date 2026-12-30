-- GM-SEUS supplement: the 12,009 array outlines drawn around the panel rows in gmseus_naip_panel_rows.
--
-- The raw result of the 2026 extraction from aerial imagery, before it was merged with other sources.
-- For solar farms use gmseus_arrays; most of these are in it already, so do not add the two.
ATTACH TABLE datasets.gmseus_naip_arrays UUID 'f78a0eb9-e99e-5e0e-8093-6f8bce42902b'
(
    tmp_array_id UInt32 COMMENT 'Joins gmseus_naip_panel_rows only. It is NOT array_id in gmseus_arrays',
    panel_rows UInt32 COMMENT 'Panel rows in the array',
    panel_row_area_m2 Float64 COMMENT 'Sum of the area of those rows',
    array_area_m2 Float64 COMMENT 'Panel rows and the gaps between them',
    perimeter_area_ratio Float64 COMMENT 'Perimeter / area of the outline, 1/m',
    source LowCardinality(String),
    version LowCardinality(String) COMMENT 'GM-SEUS release',
    longitude Float64 COMMENT 'Centre of the bounding box',
    latitude Float64 COMMENT 'Centre of the bounding box',
    -- WGS 84 longitude/latitude, rounded to 7 decimals (a centimetre). Outer rings are clockwise and
    -- holes counter-clockwise, so areaSpherical is positive.
    geometry MultiPolygon
)
ENGINE = MergeTree
ORDER BY tmp_array_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
