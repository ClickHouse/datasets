-- HLS multi-temporal crop chips: 3,854 satellite image cubes with a crop-type label per pixel.
--
-- Each row is one 224 x 224 pixel square of the United States at 30 m resolution, seen three
-- times during the 2022 growing season in six spectral bands - and beside it, for the same
-- 6.72 x 6.72 km on the ground, the USDA's judgement of what was growing in every one of those
-- 50,176 pixels. Both rasters are in the row. Nothing here is a link to a file.
--
--     -- Which crop does a pixel's near-infrared rise most sharply for, early to late season?
--     SELECT c.name, round(avg(band_mean[16]) / avg(band_mean[4]), 3) AS nir_late_over_early
--     FROM datasets.hls_crops
--     INNER JOIN datasets.hls_crops_classes AS c ON c.value = dominant_class
--     GROUP BY c.name ORDER BY nir_late_over_early DESC
--
-- The two rasters are uncompressed GeoTIFFs and the pixels are reachable by arithmetic, which
-- is what makes the imagery renderable from SQL alone - see queries/06 and queries/07.
--
--     image: 1,808,174 bytes. 224 x 224 x 18 bands x 2 = 1,806,336, so 1,838 bytes of header
--            and then signed little-endian Int16, pixel-interleaved. Band b of pixel (x, y):
--                1838 + (y * 224 + x) * 18 * 2 + (b - 1) * 2
--     mask:  52,124 bytes. 224 x 224 x 1 = 50,176, so 1,948 bytes of header and then one
--            unsigned byte per pixel:
--                1948 + (y * 224 + x)
--
-- Eighteen bands is six bands seen three times. Blue, green, red, narrow near-infrared, and two
-- shortwave infrared - HLS S30's B02, B03, B04, B8A, B11, B12 - repeated for an early, a middle
-- and a late observation. So bands 1-6 are the first date, 7-12 the second, 13-18 the third, and
-- band 4, 10 and 16 are the same near-infrared band three times. Values are surface reflectance
-- scaled by 10,000. THIS DATASET DOES NOT PUBLISH THE THREE DATES: the source says only that
-- each was chosen for low cloud between March and September 2022, and they differ from chip to
-- chip, so a comparison across chips is a comparison of three unnamed points in the season.
-- Its sibling does publish them - [hls_gapfill](../hls_gapfill/) is the same group on the same
-- grid, 3,845 of these 3,854 chips are in it, and chip_id joins the two:
--
--     SELECT c.chip_id, g.image_dates, c.dominant_class
--     FROM datasets.hls_crops AS c
--     INNER JOIN datasets.hls_gapfill_chips AS g USING (chip_id)
--
-- The mask's embedded colour table is wrong for these classes. The GeoTIFFs carry the USDA Crop
-- Data Layer's own 256-entry palette, but the fourteen classes here are a remapping of CDL's
-- hundred-odd categories, so the palette no longer lines up: a viewer that honours it paints
-- "Natural Vegetation" in CDL's corn yellow and "Forest" in CDL's cotton red. The palette to use
-- is in hls_crops_classes, and queries/07 draws with it.
--
-- The split is the source's, not arbitrary. 3,083 training chips and 771 validation, assigned by
-- the authors; a model evaluated on a different split is not comparable to the published ones.
--
-- The chips are a sample of a grid, not a map of the country. 5,000 cells were drawn from a
-- 6,720 m grid over CONUS to be representative of CDL, and 1,146 were then discarded for cloud,
-- cloud shadow or missing pixels. So `grid_row` and `grid_col` are sparse, neighbouring chips are
-- usually absent, and the surviving 3,854 are biased towards clear skies - cloudy regions are
-- under-represented in a way no filter here can undo.
--
-- Clark University CGA, funded by NASA. CC-BY-4.0.
ATTACH TABLE datasets.hls_crops UUID 'bea3d2db-3e63-5084-bc5b-3a430b3b77e9'
(
    -- 'chip_002_060', as the source names both files.
    chip_id String,
    split LowCardinality(String) COMMENT 'training (3,083 chips) or validation (771)',
    -- Row and column in the 6,720 m grid the authors laid over CDL. Sparse: see above.
    grid_row UInt16,
    grid_col UInt16,
    -- The chip's upper-left corner in EPSG:5070 (NAD83 / Conus Albers), metres - read from the
    -- GeoTIFF's own tie point, which is also the projection the pixels are gridded in.
    albers_x Int32,
    albers_y Int32,
    -- The chip centre in WGS 84, computed from albers_x/albers_y by inverting the Albers
    -- projection. This is the column to map or join on; albers_* is the column to do geometry in.
    lat Float64,
    lon Float64,
    width UInt16,
    height UInt16,
    resolution_m Float32 COMMENT 'Ground sample distance, metres per pixel',
    -- Eighteen entries, 'B02_t1' through 'B12_t3'. Identical in every row; carried so the table
    -- explains its own band order without a lookup.
    band_names Array(String),
    -- Per-band statistics over the chip's 50,176 pixels, parallel to band_names. Most questions
    -- about this dataset can be answered from these without touching `image`, and queries/06
    -- uses them to stretch the render.
    band_min Array(Int16),
    band_max Array(Int16),
    band_mean Array(Float32),
    -- Samples equal to the source's -9999 fill, over all eighteen bands. The authors discarded
    -- every chip with a missing pixel, so this is 0 throughout and the statistics above are over
    -- real observations; a non-zero value means that guarantee stopped holding.
    nodata_samples UInt32,
    -- Fourteen entries: class_pixels[v + 1] is how many of the 50,176 pixels are class v, for v
    -- from 0 (No Data) to 13 (Other). This is the mask, decoded - a crop-area query needs
    -- nothing else.
    class_pixels Array(UInt32),
    dominant_class UInt8 COMMENT 'The class with the most pixels; join hls_crops_classes for its name',
    -- The imagery itself, about 1.8 MB: 18-band Int16 GeoTIFF, uncompressed.
    image String COMMENT 'GeoTIFF, 18 bands (6 spectral x 3 dates), int16, 224x224',
    -- The labels themselves, about 51 KB: single-band UInt8 GeoTIFF, uncompressed.
    mask String COMMENT 'GeoTIFF, 1 band, uint8, 224x224, values 0-13',
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * ((1 / 2) - ((log(tan(((least(greatest(lat, -85.0511), 85.0511) + 90) / 360) * pi())) / pi()) / 2)),
    INDEX idx_x mercator_x TYPE minmax,
    INDEX idx_y mercator_y TYPE minmax
)
ENGINE = MergeTree
-- No PARTITION BY. The split is what a partition key would have been - it is the one division
-- the source itself makes and the one every user of this table starts from - so it leads the
-- sort key instead, where it prunes just as well and costs nothing. Within a split, Morton order
-- on the Web Mercator position keeps chips that are near each other on the ground near each
-- other on disk, which is what a bounding-box query wants.
ORDER BY (split, mortonEncode(mercator_x, mercator_y))
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
