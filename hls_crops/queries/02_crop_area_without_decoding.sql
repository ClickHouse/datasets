-- How much of the sample is each crop - from the labels, without decoding a single GeoTIFF.
--
-- `class_pixels` is the mask already counted: class_pixels[v + 1] is how many of a chip's 50,176
-- pixels carry class v. So the area of every crop in the whole collection is one pass over an
-- array column, and the 198 MB of mask rasters never have to be read.
--
-- A pixel is 30 x 30 m, which is 0.09 hectares.
--
-- THIS IS NOT THE CROP AREA OF THE UNITED STATES. The chips are a sample drawn to be
-- representative of the Crop Data Layer and then filtered for cloud, so the proportions here are
-- the sample's, not the country's.
SELECT
    c.name AS class,
    sum(h.class_pixels[c.value + 1]) AS pixels,
    round(sum(h.class_pixels[c.value + 1]) * 0.09) AS hectares,
    round(100 * sum(h.class_pixels[c.value + 1]) / (3854 * 50176.), 2) AS pct_of_sample,
    countIf(h.class_pixels[c.value + 1] > 0) AS chips_containing_it,
    countIf(h.dominant_class = c.value) AS chips_dominated_by_it
FROM hls_crops AS h
CROSS JOIN hls_crops_classes AS c
GROUP BY c.value, c.name
ORDER BY pixels DESC;
