-- How often Sentinel-2 looks at the same tile, by 10-degree band of latitude, in 2025. The polar
-- orbits converge towards the poles, so the swaths overlap more there: in 2025 a tile between 60
-- and 70 degrees north was seen every ~1.6 days, one near the equator every ~3.
SELECT floor((south + north) / 2 / 10) * 10 AS band_start,
       uniqExact(mgrs_tile) AS tiles,
       round(count() / uniqExact(mgrs_tile)) AS looks_per_tile,
       round(365 / (count() / uniqExact(mgrs_tile)), 1) AS days_between_looks
FROM satellite_scenes_sentinel2_l2a
WHERE toYear(datetime) = 2025
GROUP BY band_start
ORDER BY band_start;
