-- The normalised difference vegetation index for every patch, from the stored statistics.
--
-- NDVI = (NIR - red) / (NIR + red), the oldest and most useful index in remote sensing, here
-- computed from band_mean without opening a single GeoTIFF. Forest and crops sit high, water
-- goes negative because it absorbs infrared, and the built classes sit near zero.
SELECT label,
       round(avg((band_mean[8] - band_mean[4]) / (band_mean[8] + band_mean[4])), 3) AS mean_ndvi,
       round(min((band_mean[8] - band_mean[4]) / (band_mean[8] + band_mean[4])), 3) AS min_ndvi,
       round(max((band_mean[8] - band_mean[4]) / (band_mean[8] + band_mean[4])), 3) AS max_ndvi,
       count() AS patches
FROM eurosat
GROUP BY label
ORDER BY mean_ndvi DESC;
