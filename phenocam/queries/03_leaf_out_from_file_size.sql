-- Spring, measured in bytes - without decoding a single image.
--
-- A JPEG is as large as its picture is detailed. A bare winter canopy against the sky is a
-- few broad areas of colour; a canopy in leaf is millions of edges. So the size of the midday
-- image of a deciduous forest climbs in spring and falls in autumn, and the week it climbs is
-- leaf-out. This is a proxy - snow, haze and a change of camera all move it - but the shape of
-- the year is unmistakable, and `bytes` means the query never reads the images at all.
SELECT
    toISOWeek(local_time) AS week,
    round(median(bytes) / 1024) AS median_kb,
    bar(median(bytes), 150000, 450000, 40) AS size
FROM phenocam_images
WHERE site = 'harvard' AND NOT infrared
  AND toYear(local_time) = 2021
  AND toHour(local_time) BETWEEN 11 AND 13
GROUP BY week
ORDER BY week;
