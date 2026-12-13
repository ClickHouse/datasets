-- Pairing each infrared exposure with its RGB twin.
--
-- An IR-capable camera takes the RGB image and then, with the IR-cut filter out, a second
-- one. Usually they share a timestamp to the second; on some cameras the IR one lands a few
-- seconds or minutes later, so an exact join loses them. ASOF JOIN takes the nearest RGB image
-- at or before each IR one, and the gap says how often the exact join would have been enough.
SELECT
    ir.site,
    count() AS pairs,
    countIf(ir.local_time = rgb.local_time) AS same_second,
    max(dateDiff('second', rgb.local_time, ir.local_time)) AS widest_gap_s
FROM (SELECT site, local_time FROM phenocam_images
      WHERE infrared AND local_time >= '2021-06-01' AND local_time < '2021-07-01') AS ir
ASOF JOIN (SELECT site, local_time FROM phenocam_images
           WHERE NOT infrared AND local_time >= '2021-05-31' AND local_time < '2021-07-01') AS rgb
    ON ir.site = rgb.site AND ir.local_time >= rgb.local_time
GROUP BY ir.site
ORDER BY same_second / pairs
LIMIT 1000;
