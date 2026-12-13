-- The cloudiest and clearest places on Earth, as Sentinel-2 sees them: the mean cloud cover of
-- every look at each tile over 2023-2025, for tiles seen at least 200 times. Edge-of-swath looks
-- are left out (nodata_pixel_percentage < 50), because their cloud cover is a fraction of a
-- sliver.
SELECT mgrs_tile,
       count() AS looks,
       round(avg(cloud_cover), 1) AS mean_cloud_cover,
       round(avg((south + north) / 2), 2) AS lat,
       round(avg((west + east) / 2), 2) AS lon
FROM satellite_scenes_sentinel2_l2a
WHERE datetime >= '2023-01-01' AND datetime < '2026-01-01' AND nodata_pixel_percentage < 50
GROUP BY mgrs_tile
HAVING looks >= 200
ORDER BY mean_cloud_cover DESC
LIMIT 1000;
