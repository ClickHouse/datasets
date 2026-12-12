-- The Sentinel-1 constellation month by month: 1A from 2014, 1B from September 2016 until its
-- failure in December 2021, three years of 1A alone, then 1C from March 2025 and 1D from March
-- 2026. The archive holds no 1A scene after 2026-06-29.
SELECT toStartOfMonth(datetime) AS month,
       countIf(platform = 'SENTINEL-1A') AS s1a,
       countIf(platform = 'SENTINEL-1B') AS s1b,
       countIf(platform = 'SENTINEL-1C') AS s1c,
       countIf(platform = 'SENTINEL-1D') AS s1d
FROM satellite_scenes_sentinel1_grd
GROUP BY month
ORDER BY month
FORMAT Chart;
