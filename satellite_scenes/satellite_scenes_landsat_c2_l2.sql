-- Every Landsat Collection 2 Level-2 scene in the Microsoft Planetary Computer archive: Landsat 4
-- and 5 (TM), 7 (ETM+), 8 and 9 (OLI/TIRS), from 1982 to now, ~10 million scenes. Surface
-- reflectance and surface temperature, processed by the USGS; the catalog of it, with the URL of
-- every band file.
--
-- One row is one WRS-2 scene: a ~185 km frame at a fixed (path, row) of the Worldwide Reference
-- System, revisited every 16 days by each satellite. Paths number westward from 1 to 233, rows run
-- from 1 near the north pole to 248; a place is in one or two paths and one or two rows.
--
-- collection_category is the USGS quality tier. T1 is geometrically and radiometrically fit for
-- time series, T2 is not (usually cloud defeated the geometric correction), and RT is real-time
-- processing that is replaced by T1 or T2 within about a month - so a recent RT scene's id changes
-- when it is reprocessed, and the old id goes away.
--
-- assets maps the asset key ('red', 'nir08', 'qa_pixel', 'lwir11', ...) to its href, a Cloud
-- Optimized GeoTIFF on Azure Blob Storage that needs a free Planetary Computer SAS token.
ATTACH TABLE datasets.satellite_scenes_landsat_c2_l2 UUID '6b02b4b0-77b3-51df-8473-5ec4630b5284'
(
    id String CODEC(ZSTD(3)),                                      -- STAC item id, e.g. LC08_L2SP_036014_20210510_02_T1
    datetime DateTime64(6, 'UTC'),                  -- scene centre time
    platform LowCardinality(String),                -- landsat-4 .. landsat-9
    instruments Array(LowCardinality(String)),      -- ['tm'], ['etm+'], ['oli', 'tirs']
    scene_id String CODEC(ZSTD(3)),                                -- landsat:scene_id, the older Landsat scene identifier
    wrs_path UInt16,                                -- landsat:wrs_path (the source writes '036')
    wrs_row UInt16,                                 -- landsat:wrs_row
    wrs_type LowCardinality(String),                -- landsat:wrs_type
    collection_category LowCardinality(String),     -- T1, T2 or RT
    collection_number LowCardinality(String),       -- '02'
    correction LowCardinality(String),              -- L2SP (reflectance + temperature) or L2SR (reflectance only)
    cloud_cover Float64,                            -- eo:cloud_cover, percent of the scene
    cloud_cover_land Float64,                       -- landsat:cloud_cover_land, percent of the land in it
    sun_azimuth Float64,                            -- view:sun_azimuth, degrees
    sun_elevation Float64,                          -- view:sun_elevation, degrees
    off_nadir Float64,                              -- view:off_nadir, degrees; integer in most files, float in some
    gsd UInt16,                                     -- metres
    proj_epsg UInt32,                               -- proj:epsg, the UTM zone (or 3031 polar stereographic for Antarctica)
    proj_shape Array(UInt32),                       -- [rows, columns] of the 30 m grid
    proj_transform Array(Float64),                  -- GDAL-style affine transform
    doi LowCardinality(String),                     -- sci:doi of the product
    description LowCardinality(String),
    created DateTime64(6, 'UTC'),                   -- when the STAC item was created
    footprint MultiPolygon CODEC(ZSTD(3)),                         -- lon/lat; a polygon is wrapped in a one-element MultiPolygon
    footprint_type LowCardinality(String),          -- what the source had: Polygon or MultiPolygon
    west Float64,                                   -- bbox, degrees
    south Float64,
    east Float64,
    north Float64,
    assets Map(LowCardinality(String), String) CODEC(ZSTD(3)),     -- asset key -> href
    source_file LowCardinality(String),             -- the export file this row came from (satellite_scenes_files.file)
    exported_at DateTime,                           -- that file's Last-Modified; the ReplacingMergeTree version
    INDEX idx_west west TYPE minmax GRANULARITY 1,
    INDEX idx_east east TYPE minmax GRANULARITY 1,
    INDEX idx_south south TYPE minmax GRANULARITY 1,
    INDEX idx_north north TYPE minmax GRANULARITY 1
)
ENGINE = ReplacingMergeTree(exported_at)
ORDER BY (wrs_path, wrs_row, datetime, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
