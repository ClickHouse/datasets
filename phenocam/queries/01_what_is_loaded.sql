-- What is loaded, against what the archive says it has.
--
-- phenocam_daily_counts is the network's own inventory; the image table should match it to
-- within a few hundred images a year (days the archive counts but cannot serve).
SELECT
    toYear(c.date) AS year,
    sum(c.rgb_count + c.ir_count) AS archive_says,
    sum(i.n) AS loaded,
    round(100 * loaded / archive_says, 2) AS pct,
    uniqExactIf(c.site, c.rgb_count > 0) AS cameras
FROM phenocam_daily_counts AS c
LEFT JOIN (SELECT site, toDate32(local_time) AS date, count() AS n
           FROM phenocam_images GROUP BY ALL) AS i USING (site, date)
GROUP BY year
ORDER BY year;
