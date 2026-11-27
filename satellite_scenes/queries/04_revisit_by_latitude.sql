-- How often Sentinel-2 looks at the same tile, by latitude, in 2025. The orbits converge towards
-- the poles, so swaths overlap more and a tile far north is seen far more often than one on the
-- equator - and Sentinel-2 images only in daylight, so the polar winter pulls the other way.
SELECT round((south + north) / 2 / 10) * 10 AS latitude,
       uniqExact(mgrs_tile) AS tiles,
       round(count() / uniqExact(mgrs_tile)) AS looks_per_tile,
       round(365 / (count() / uniqExact(mgrs_tile)), 1) AS days_between_looks
FROM satellite_scenes_sentinel2_l2a
WHERE toYear(datetime) = 2025
GROUP BY latitude
ORDER BY latitude;
