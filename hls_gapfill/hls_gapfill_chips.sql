-- Cloud-free satellite chips with the dates they were taken, and a masked copy to rebuild.
--
-- 7,851 squares of the contiguous United States, 224 x 224 pixels at 30 m, each seen three
-- times during 2022 in six spectral bands - the same shape as [hls_crops](../hls_crops/), for
-- a different question. There the chips carry a crop label per pixel; here they carry the
-- three acquisition dates, the pixel quality behind each one, and for the validation set a
-- second copy of the imagery with clouds punched out of it. The task is to put back what the
-- cloud hid.
--
--     -- How far apart are the three looks at each chip?
--     SELECT dateDiff('day', image_dates[1], image_dates[3]) AS span, count()
--     FROM datasets.hls_gapfill_chips GROUP BY span ORDER BY span
--
-- This is where hls_crops' MISSING DATES LIVE. The two datasets are from the same group and sit
-- on the same CONUS grid, and 3,845 of hls_crops' 3,854 chips are here too - 3,841 of them byte
-- for byte the same GeoTIFF, the other four being cells where the two papers picked different
-- scenes. hls_crops publishes no acquisition dates; this table does, and `chip_id` joins them:
--
--     SELECT g.image_dates, c.dominant_class
--     FROM datasets.hls_gapfill_chips AS g
--     INNER JOIN datasets.hls_crops AS c USING (chip_id)
--
-- The overlap is not a copy of one dataset into the other: 4,006 chips here are not in
-- hls_crops, and 9 of hls_crops' are not here.
--
-- The rasters are uncompressed and the pixels are reachable by arithmetic. `image` and
-- `masked_image` are 1,808,174 bytes: 1,838 of TIFF header and then 903,168 signed
-- little-endian Int16, pixel-interleaved, so band b of pixel (x, y) is at 1-based index
-- (y * 224 + x) * 18 + b of reinterpret(substring(image, 1839), 'Array(Int16)'). Do not reach
-- for substring() per pixel - see hls_crops.sql for why that cannot run.
--
-- Eighteen bands is six bands seen three times: B02, B03, B04, B8A, B11, B12 at each of
-- image_dates[1], [2] and [3]. Bands 1-6 are the first date, 7-12 the second, 13-18 the third.
-- Surface reflectance scaled by 10,000.
--
-- `masked_image` IS EMPTY FOR THE TRAINING SET, AND THAT IS THE DESIGN. The authors pre-masked
-- only the validation chips so that every model is scored against the same holes; for training
-- you are meant to paste a mask from hls_gapfill_cloud_masks onto a clear chip yourself, which
-- is why there are 20,048 masks and only 1,620 masked chips. Where it is present it is the same
-- GeoTIFF with every band of the masked time steps set to zero over the cloud.
--
-- The source's own counts are slightly off, in both directions, and the numbers here are what
-- the files say. The README claims 7,852 chips; the catalogue lists 7,852 but chip_421_329 has
-- no file, so there are 7,851. It claims 20,042 cloud masks; there are 20,048.
--
-- Clark University CGA, funded by NASA. CC-BY-4.0. doi:10.5281/zenodo.11281740.
ATTACH TABLE datasets.hls_gapfill_chips UUID 'e84c74e2-93cb-5093-9b4c-2a62f87c2127'
(
    -- 'chip_003_062'. The same identifier, and the same grid cell, as in hls_crops.
    --
    -- Derived from the raster's own tie point, not from the filename, because the source
    -- misfiles its validation set by one position - see source_filename below.
    chip_id String,
    -- The name the file is actually published under, without '.tif'. Equal to chip_id for all
    -- 6,231 training chips and for none of the 1,620 validation ones: sort the validation ids
    -- and the file named v[i] holds the imagery of v[i+1], for 1,619 of 1,619 consecutive
    -- pairs. So chip_002_060's imagery is absent from this dataset entirely, and
    -- chip_421_329's - which the source's own catalogue lists with no file - is here under the
    -- name before it. The tie point, the catalogue's coordinates and byte-equality with
    -- hls_crops all agree that the raster is right and the name is wrong.
    source_filename String,
    split LowCardinality(String) COMMENT 'train (6,231 chips) or validate (1,620)',
    grid_row UInt16,
    grid_col UInt16,
    -- Upper-left corner in EPSG:5070 (NAD83 / Conus Albers), metres, from the GeoTIFF tie point.
    albers_x Int32,
    albers_y Int32,
    -- The chip centre in WGS 84, as the source's own catalogue gives it. The monitor checks it
    -- against inverting the Albers tie point, which agrees to within a pixel.
    lat Float64,
    lon Float64,
    -- The HLS tile the scenes came from, e.g. '10UEV'. Military grid, not the chip grid.
    hls_tile LowCardinality(String),
    -- The three acquisition dates, early to late. Between 1 and 200 days apart, and DIFFERENT
    -- For every chip - "time step 2" is not a date and two chips' second observations may be
    -- four months apart.
    image_dates Array(Date),
    width UInt16,
    height UInt16,
    resolution_m Float32,
    band_names Array(String),
    band_min Array(Int16),
    band_max Array(Int16),
    band_mean Array(Float32),
    nodata_samples UInt32 COMMENT 'Samples equal to the source -9999 fill, over all 18 bands',
    -- From the catalogue: how many of the 50,176 pixels passed the HLS quality mask at each of
    -- the three dates, and the percentage that did not. These chips were selected for being
    -- clear, so valid_pixels is near 50,176 throughout; bad_pct is what the selection filtered on.
    valid_pixels Array(UInt32),
    bad_pct Array(Float32),
    na_count UInt32,
    -- Pixels blanked in masked_image at each of the three dates, computed from the two rasters:
    -- a pixel counts when all six of that date's bands are zero in masked_image and were not in
    -- image. [0, 0, 0] for every training chip. The validation set covers all seven non-empty
    -- combinations of dates in equal proportion.
    masked_pixels Array(UInt32),
    image String COMMENT 'GeoTIFF, 18 bands (6 spectral x 3 dates), int16, 224x224',
    masked_image String COMMENT 'The same GeoTIFF with the cloud zeroed out; empty for training chips',
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * ((1 / 2) - ((log(tan(((least(greatest(lat, -85.0511), 85.0511) + 90) / 360) * pi())) / pi()) / 2)),
    INDEX idx_x mercator_x TYPE minmax,
    INDEX idx_y mercator_y TYPE minmax
)
ENGINE = MergeTree
-- No PARTITION BY. The split leads the sort key instead - it is the one division the source
-- makes, the one every user starts from, and the only place masked_image is non-empty - and
-- within it Morton order on the Web Mercator position keeps neighbours together.
ORDER BY (split, mortonEncode(mercator_x, mercator_y))
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
