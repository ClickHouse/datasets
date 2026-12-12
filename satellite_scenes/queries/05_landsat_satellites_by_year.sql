-- Forty years of Landsat, one column per satellite: Landsat 4 from 1982, Landsat 5 from 1984 to
-- 2012, Landsat 7 from 1999 to 2024, Landsat 8 from 2013 and Landsat 9 from late 2021 - and the
-- 1980s and 90s at about a third of today's yearly count.
SELECT toYear(datetime) AS year,
       countIf(platform = 'landsat-4') AS l4,
       countIf(platform = 'landsat-5') AS l5,
       countIf(platform = 'landsat-7') AS l7,
       countIf(platform = 'landsat-8') AS l8,
       countIf(platform = 'landsat-9') AS l9,
       count() AS scenes
FROM satellite_scenes_landsat_c2_l2
GROUP BY year
ORDER BY year
FORMAT Chart;
