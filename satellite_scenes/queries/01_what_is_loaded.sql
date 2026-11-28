-- The four archives side by side: how many scenes, over which years, from which satellites.
-- The UNION ALL is wrapped so that ORDER BY sorts the whole result; written after the last
-- SELECT it would belong to that SELECT alone.
SELECT * FROM
(
    SELECT 'Sentinel-2 L2A' AS archive, count() AS scenes, min(datetime) AS first, max(datetime) AS last,
           arraySort(groupUniqArray(platform)) AS platforms
    FROM satellite_scenes_sentinel2_l2a
    UNION ALL
    SELECT 'Landsat C2 L2', count(), min(datetime), max(datetime), arraySort(groupUniqArray(platform))
    FROM satellite_scenes_landsat_c2_l2
    UNION ALL
    SELECT 'Sentinel-1 GRD', count(), min(datetime), max(datetime), arraySort(groupUniqArray(platform))
    FROM satellite_scenes_sentinel1_grd
    UNION ALL
    SELECT 'Sentinel-1 RTC', count(), min(datetime), max(datetime), arraySort(groupUniqArray(platform))
    FROM satellite_scenes_sentinel1_rtc
)
ORDER BY scenes DESC;
