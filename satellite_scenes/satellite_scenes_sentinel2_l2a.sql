-- Every Sentinel-2 Level-2A scene in the Microsoft Planetary Computer archive, since 2015: one row
-- per MGRS tile per overpass, ~45 million of them. The catalog, not the pixels: where and when the
-- picture was taken, how cloudy it was, what the scene classification found in it, and the URL of
-- every band file.
--
-- One row is one granule: a 109.8 km square of the military grid (mgrs_tile) cut out of one
-- datatake. A tile on the edge of the swath is partly empty - nodata_pixel_percentage says how
-- much - and neighbouring tiles overlap by ~10 km, so a place near a tile edge is in more than one
-- row per overpass.
--
-- The *_percentage columns are the L2A scene classification (SCL) summarised over the tile, as the
-- processor (Sen2Cor; run by Esri for the reprocessed archive) writes it into the product metadata.
--
-- assets maps the asset key ('B04', 'SCL', 'visual', ...) to its href. The band files are Cloud
-- Optimized GeoTIFFs on Azure Blob Storage; reading one needs a free Planetary Computer SAS token
-- appended to the URL, see the README.
--
-- The sort key leads with the tile, which is the spatial key the archive itself uses: asking for
-- one place's history reads one tile's rows. Every table has the same ReplacingMergeTree(exported_at)
-- on a key ending in id, so loading a newer export of a month twice is harmless; the minmax
-- indexes on the bbox let a point query that does not know its tile skip most of the table.
ATTACH TABLE datasets.satellite_scenes_sentinel2_l2a UUID '76f1d368-47f4-5618-9ec8-631abf3c7970'
(
    id String CODEC(ZSTD(3)),                                      -- STAC item id, e.g. S2B_MSIL2A_20200605T183919_R070_T12VWK_20200826T073620
    datetime DateTime64(6, 'UTC'),                  -- acquisition time (the datatake sensing start)
    platform LowCardinality(String),                -- Sentinel-2A, Sentinel-2B, Sentinel-2C
    constellation LowCardinality(String),
    instruments Array(LowCardinality(String)),
    mgrs_tile LowCardinality(String),               -- s2:mgrs_tile, e.g. 12VWK: UTM zone, latitude band, 100 km square
    relative_orbit UInt16,                          -- sat:relative_orbit, 1..143
    orbit_state LowCardinality(String),             -- sat:orbit_state; Sentinel-2 images descending, by day
    proj_epsg UInt32,                               -- proj:epsg, the UTM zone the tile is gridded in (326zz north, 327zz south)
    cloud_cover Float64,                            -- eo:cloud_cover, percent
    high_proba_clouds_percentage Float64,
    medium_proba_clouds_percentage Float64,
    thin_cirrus_percentage Float64,
    cloud_shadow_percentage Float64,
    vegetation_percentage Float64,
    not_vegetated_percentage Float64,
    water_percentage Float64,
    snow_ice_percentage Float64,
    unclassified_percentage Float64,
    dark_features_percentage Nullable(Float64),     -- ESA stopped reporting it: null for ~11 M recent scenes
    nodata_pixel_percentage Float64,                -- how much of the tile is outside the swath
    degraded_msi_data_percentage Float64,
    saturated_defective_pixel_percentage Float64,
    mean_solar_zenith Float64,                      -- degrees; 90 - sun elevation
    mean_solar_azimuth Float64,                     -- degrees
    reflectance_conversion_factor Float64,          -- Earth-Sun distance correction
    product_type LowCardinality(String),            -- S2MSI2A
    processing_baseline LowCardinality(String),     -- e.g. 02.12, 05.11. From 04.00 reflectances carry a +1000 offset
    datatake_type LowCardinality(String),           -- INS-NOBS (nominal), INS-RAW, INS-VIC, ...
    datatake_id String CODEC(ZSTD(3)),
    granule_id String CODEC(ZSTD(3)),
    datastrip_id String CODEC(ZSTD(3)),
    product_uri String CODEC(ZSTD(3)),                             -- the .SAFE product name ESA distributes
    generation_time DateTime64(3, 'UTC'),           -- when the L2A product was generated; years after acquisition for the reprocessed archive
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
ORDER BY (mgrs_tile, datetime, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
