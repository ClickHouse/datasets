-- Reading pixels out of the stored GeoTIFFs, without a TIFF decoder.
--
-- All three rasters in this dataset are uncompressed, so the samples are a flat little-endian
-- array after a fixed header:
--
--     image, masked_image   1,838 bytes of header, then 903,168 Int16 (18 bands x 50,176 px)
--     mask                    412 bytes of header, then  50,176 UInt8 (0 or 1)
--
-- reinterpret() turns the byte range into an array in one step. DO NOT use substring() per
-- pixel: a String column inside a lambda is replicated once per array element, which for the
-- 18-band cube is 1.49 TiB.
--
-- This checks the stored band statistic against the stored pixels, and shows exactly which
-- samples the masking zeroed - the thing a model has to put back.
WITH 18 AS nbands, 224 * 224 AS npx,
     reinterpret(substring(image, 1839), 'Array(Int16)') AS truth,
     reinterpret(substring(masked_image, 1839), 'Array(Int16)') AS gap
SELECT
    chip_id,
    source_filename,
    image_dates,
    masked_pixels,
    band_mean[1] AS stored_mean_of_band_1,
    arrayAvg(arrayMap(p -> truth[p * nbands + 1], range(npx))) AS recomputed,
    -- Samples the mask blanked, per date. Six bands a pixel, so these are masked_pixels * 6
    -- give or take the handful of pixels that were already zero.
    arrayMap(s -> arrayCount(p -> gap[p * nbands + s * 6 + 1] = 0
                               AND truth[p * nbands + s * 6 + 1] != 0, range(npx)), range(3)) AS blanked_in_band_1,
    -- The centre pixel on each of the three dates, six bands at a time.
    arrayMap(s -> arrayMap(b -> truth[(112 * 224 + 112) * nbands + s * 6 + b], range(1, 7)), range(3)) AS centre_pixel
FROM hls_gapfill_chips
WHERE chip_id = 'chip_027_083';
