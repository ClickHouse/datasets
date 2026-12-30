-- GM-SEUS panel rows: the outlines of 5.4 million rows of solar panels.
--
-- One row is one continuous strip of panels seen from above, not one module; a tracker row is often
-- 90 m long. Drawn from OpenStreetMap, other studies and the project's own extraction from
-- NAIP aerial imagery. Join to gmseus_arrays by array_id.
--
--     -- The rows in a box around Ivanpah, Nevada.
--     SELECT count(), round(sum(area_m2)) FROM datasets.gmseus_panel_rows
--     WHERE longitude BETWEEN -115.6 AND -115.3 AND latitude BETWEEN 35.5 AND 35.9
--
-- Not every row was detected, and a long row may be split in two: 9,329 arrays have none at all.
ATTACH TABLE datasets.gmseus_panel_rows UUID '8b6f9e9f-5292-54cf-af37-af2bf1a160fb'
(
    panel_id UInt32 COMMENT 'Unique within a release; not stable between releases',
    array_id UInt32,
    source LowCardinality(String) COMMENT 'Where the outline came from; GMSEUS_NAIP_* is their own extraction',
    area_m2 Float64 COMMENT 'Area seen from above, so a tilted row looks smaller than it is',
    width_m Float64 COMMENT 'Short edge',
    length_m Float64 COMMENT 'Long edge',
    azimuth_deg Float64 COMMENT 'The way the row faces, 90 to 270 degrees from north: across the long edge for trackers too, whatever the source README says',
    mount LowCardinality(String) COMMENT 'fixed_axis, single_axis or dual_axis',
    spacing_m Nullable(Float64) COMMENT 'Gap to the nearest neighbouring row',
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
