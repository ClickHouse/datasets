-- The land the world's mines occupy, traced by hand from satellite imagery: three independent
-- maps of it in one table.
--
-- `source` says which map a polygon belongs to, and the three must not be summed together - they
-- are the same mines drawn three times:
--
--   maus_v1      Maus et al. 2020, 21,060 polygons, ~57,000 km2. Sentinel-2 2019 mosaic, within
--                10 km of the ~6,000 active mines of the S&P (SNL) database.
--   maus_v2      Maus et al. 2022, 44,929 polygons, 101,583 km2. The same method over 34,820 S&P
--                coordinates, adding artisanal and small-scale mining. Supersedes v1, which is kept
--                because papers cite it and because the difference between the two is a map of
--                what the first pass missed.
--   tang_werner  Tang & Werner 2023, 74,548 polygons, ~66,000 km2. Drawn from high-resolution
--                imagery, these follow the edge of each feature - pit, dump, tailings dam, heap
--                leach pad - and leave out the ground between them, where Maus draws one polygon
--                round the lot. That is why it has more polygons and less area.
--
-- Licences differ by source: Maus is CC BY-SA 4.0 (adaptations must be shared alike), Tang &
-- Werner CC BY 4.0. Cite the papers - see the README.
--
-- **The geometry is WGS 84 longitude/latitude for all three.** Maus ships it that way. Tang &
-- Werner ship a shapefile in EASE-Grid (cylindrical equal-area on the WGS 84 ellipsoid, standard
-- parallel 30 degrees), which the loader inverts; the monitor checks the result against the
-- source's own area for every polygon, which a wrong inversion fails by tens of percent.
--
-- **`area_km2` is the source's number, not ours.** Maus computed it geodesically; Tang & Werner's
-- is the planar area in the equal-area projection. `areaSpherical(geom) * 40589732.5` (the mean
-- Earth radius squared, in km2) reproduces either to about half a percent, and is what to use for
-- a polygon you have clipped or merged yourself.
ATTACH TABLE datasets.mining_polygons UUID 'e20530ba-6bc7-5966-a5be-122e1d782060'
(
    source LowCardinality(String) COMMENT 'Which map: maus_v1, maus_v2 or tang_werner. Never sum across sources - they draw the same mines',
    feature_id UInt32 COMMENT 'The source''s own feature id: the GeoPackage fid for Maus, OBJECTID for Tang & Werner. Unique within a source',
    iso3 LowCardinality(String) COMMENT 'ISO 3166-1 alpha-3 code of the country, as Maus assigned it. Empty for tang_werner, which records no country',
    country LowCardinality(String) COMMENT 'Country name as Maus wrote it. Empty for tang_werner',
    label String COMMENT 'tang_werner only: the Name the digitiser left on the polygon, verbatim. It is not a commodity: 90% are the drawing tool''s defaults (Placemark, and the Chinese for polygon and unnamed polygon) and most of the rest single digits. Kept because it is in the source; do not group by it. Empty for Maus',
    area_km2 Float64 COMMENT 'Area in square kilometres as the source computed it (Maus: geodesic; Tang & Werner: planar in the equal-area EASE-Grid projection)',
    geom MultiPolygon COMMENT 'The outline, WGS 84 longitude/latitude; in each polygon the first ring is the outside and any others are holes. Every Maus feature is one polygon; a Tang & Werner feature may be several',
    lon Float64 COMMENT 'Centre of the bounding box, degrees. What the sort key is built from and what a filter by region should use',
    lat Float64 COMMENT 'Centre of the bounding box, degrees',
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * ((1 / 2) - ((log(tan(((least(greatest(lat, -85.0511), 85.0511) + 90) / 360) * pi())) / pi()) / 2)),
    INDEX idx_x mercator_x TYPE minmax,
    INDEX idx_y mercator_y TYPE minmax
)
ENGINE = MergeTree
-- Source first, because every honest query picks one; then the Morton curve every footprint table
-- in this collection uses, so neighbours on the ground are neighbours on disk.
ORDER BY (source, mortonEncode(mercator_x, mercator_y))
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
