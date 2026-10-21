-- EuroSAT: 27,000 labelled Sentinel-2 patches, with the imagery itself.
--
-- The standard benchmark for land-use classification from satellite imagery. Each row is one
-- 64x64 pixel patch of Sentinel-2 at 10 m resolution, all thirteen bands, with the land-use
-- class a human assigned to it - and the GeoTIFF is in the row, not a link to one.
--
--     -- The near-infrared signature of vegetation, straight out of the band statistics.
--     SELECT label, round(avg(band_mean[8]), 0) AS nir, round(avg(band_mean[4]), 0) AS red
--     FROM datasets.eurosat GROUP BY label ORDER BY nir / red DESC
--
-- THE IMAGE IS A 107 KB CLOUD-OPTIMIZED GeoTIFF in `image`, uint16, thirteen bands, in the
-- UTM projection the Sentinel-2 tile was delivered in - so `crs` differs between rows and is
-- not WGS 84. `lat` and `lon` are the patch centre in degrees, computed from the STAC bbox,
-- and are the right thing to join or map on.
--
-- THE BAND STATISTICS ARE PRECOMPUTED, which is what makes this table useful without decoding
-- anything: band_mean[4] is the mean of band 4 over the patch's 4,096 pixels. The arrays are
-- parallel and thirteen long, in Sentinel-2 band order - B01 coastal aerosol through B12 SWIR,
-- with B08A as the ninth. Most questions about this dataset can be answered from them alone.
--
-- 2,700 PATCHES PER CLASS, EXACTLY. The ten classes are balanced by construction, so a
-- classifier's accuracy here is not inflated by a skewed prior - and a count by label that is
-- not 2,700 means the load is incomplete.
ATTACH TABLE datasets.eurosat UUID 'd62c5c25-6e74-518d-8dc1-6fa0f87f6807'
(
    -- 'annual-crop-1'. The class and the number, as the source names its directories.
    id String,
    label LowCardinality(String) COMMENT 'One of the ten land-use classes',
    lat Float64 COMMENT 'Patch centre, WGS 84',
    lon Float64,
    bbox_min_lon Float64,
    bbox_min_lat Float64,
    bbox_max_lon Float64,
    bbox_max_lat Float64,
    crs LowCardinality(String) COMMENT 'The UTM zone the GeoTIFF is in, e.g. EPSG:32635',
    width UInt16,
    height UInt16,
    resolution_m Float32 COMMENT 'Ground sample distance, metres per pixel',
    band_names Array(String),
    band_min Array(Float32),
    band_max Array(Float32),
    band_mean Array(Float32),
    band_stddev Array(Float32),
    -- The patch itself: a cloud-optimized GeoTIFF, about 107 KB.
    image String COMMENT 'GeoTIFF, 13 bands, uint16',
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * ((1 / 2) - ((log(tan(((least(greatest(lat, -85.0511), 85.0511) + 90) / 360) * pi())) / pi()) / 2)),
    INDEX idx_x mercator_x TYPE minmax,
    INDEX idx_y mercator_y TYPE minmax
)
ENGINE = MergeTree
-- No PARTITION BY. The label is what a partition key would have been - it is how the source
-- lays the files out and how anyone selects from this table - so it leads the sort key
-- instead, where it prunes just as well and costs nothing.
ORDER BY (label, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
