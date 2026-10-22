-- The dates hls_crops does not publish.
--
-- [hls_crops](../hls_crops/) and this dataset come from the same group and sit on the same CONUS
-- grid, and 3,845 of hls_crops' 3,854 chips are here too - 3,841 of them byte for byte the same
-- GeoTIFF, the other four being cells where the two papers picked different scenes. hls_crops has a crop label for every pixel and no acquisition
-- dates; this has the dates and no labels. `chip_id` is the join.
--
-- What comes out is when each crop's chips were looked at, and how far apart - which is the
-- missing axis in any seasonal reading of hls_crops.
SELECT
    k.name AS dominant_crop,
    count() AS chips,
    round(avg(dateDiff('day', g.image_dates[1], g.image_dates[3]))) AS avg_days_covered,
    min(g.image_dates[1]) AS earliest_first_look,
    max(g.image_dates[3]) AS latest_last_look
FROM hls_gapfill_chips AS g
INNER JOIN hls_crops AS c USING (chip_id)
INNER JOIN hls_crops_classes AS k ON k.value = c.dominant_class
GROUP BY k.name
ORDER BY chips DESC;
