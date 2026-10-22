-- Where the sample actually looks, by state-sized bucket of latitude and longitude.
--
-- The grid was laid over the Crop Data Layer and sampled to represent it, so the density here is
-- a map of where the USDA has cropland to classify: the Corn Belt is thick with chips, the Great
-- Basin has almost none. Cloud filtering then thinned the humid east a second time.
SELECT
    floor(lat) AS lat_band,
    count() AS chips,
    round(avg(class_pixels[4] + class_pixels[5]) / 50176 * 100, 1) AS pct_corn_or_soy,
    round(avg(class_pixels[7]) / 50176 * 100, 1) AS pct_developed_or_barren,
    topK(3)(dominant_class) AS commonest_dominant_classes
FROM hls_crops
GROUP BY lat_band
ORDER BY lat_band;
