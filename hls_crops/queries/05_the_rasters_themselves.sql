-- Reading pixels out of the stored GeoTIFFs, without a TIFF decoder.
--
-- Both files are uncompressed, so the samples are a flat little-endian array after a fixed
-- header: 1,838 bytes for the 18-band image, 1,948 for the single-band mask. reinterpret()
-- turns the byte range into an array in one step.
--
--     DO NOT reach for substring() per pixel. arrayMap(p -> reinterpretAsInt16(substring(image,
--     ...)), range(50176)) is correct and will not run: a String column inside a lambda is
--     replicated once per array element, which for this table is 1.49 TiB.
--
-- This recomputes band 1's mean for one chip and checks it against the stored statistic - the
-- same thing the dataset's monitor does for a hundred chips on every run.
WITH 18 AS nbands, 224 * 224 AS npx,
     reinterpret(substring(image, 1839), 'Array(Int16)') AS samples,
     reinterpret(substring(mask, 1949), 'Array(UInt8)') AS classes
SELECT
    chip_id,
    length(samples) AS samples_in_the_cube,
    length(classes) AS labelled_pixels,
    band_mean[1] AS stored_mean_of_band_1,
    arrayAvg(arrayMap(p -> samples[p * nbands + 1], range(npx))) AS recomputed,
    -- The centre pixel of the chip, all eighteen bands, and what the USDA says is growing there.
    arrayMap(b -> samples[(112 * 224 + 112) * nbands + b], range(1, 19)) AS centre_pixel,
    classes[112 * 224 + 112 + 1] AS centre_class
FROM hls_crops
WHERE chip_id = 'chip_003_062';
