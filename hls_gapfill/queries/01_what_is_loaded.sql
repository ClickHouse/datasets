-- What is in the two tables.
--
-- 7,851 cloud-free chips with the three dates each was photographed on, 1,620 of them with a
-- second copy that has a cloud punched out of it, and 20,048 real cloud shapes to make more.
SELECT *
FROM (
    SELECT 'chips' AS what, split AS part, count() AS rows,
           formatReadableSize(sum(length(image) + length(masked_image))) AS raster_bytes,
           toString(min(image_dates[1])) AS earliest,
           toString(max(image_dates[3])) AS latest
    FROM hls_gapfill_chips
    GROUP BY split
    UNION ALL
    SELECT 'cloud masks', 'train', count(), formatReadableSize(sum(length(mask))), '', ''
    FROM hls_gapfill_cloud_masks
)
ORDER BY what, part;
