-- A quadkey is a z-order curve, so a prefix is a square region of the planet and a prefix match
-- is a range scan on the sort key. '0230' covers roughly the north-eastern United States.
SELECT quarter_start,
       round(sum(avg_d_kbps * tests) / sum(tests) / 1000, 1) AS download_mbps,
       count() AS tiles, formatReadableQuantity(sum(tests)) AS tests
FROM ookla_performance
WHERE type = 'fixed' AND quadkey LIKE '0230%'
GROUP BY quarter_start ORDER BY quarter_start;
