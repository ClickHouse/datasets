-- The ten classes, and what each looks like in the band statistics.
--
-- The classes are NOT balanced - 3,000 / 2,500 / 2,000 - which is worth knowing before
-- reporting any accuracy figure against this benchmark.
SELECT label,
       count() AS patches,
       round(avg(band_mean[4])) AS red,
       round(avg(band_mean[8])) AS nir,
       round(avg(band_mean[8]) / avg(band_mean[4]), 2) AS nir_over_red,
       round(avg(length(image)) / 1024) AS mean_image_kb
FROM eurosat
GROUP BY label
ORDER BY nir_over_red DESC;
