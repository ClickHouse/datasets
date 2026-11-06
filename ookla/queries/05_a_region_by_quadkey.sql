-- A quadkey is a z-order curve, so a prefix is a square region of the planet and a prefix match
-- is a range scan on the sort key. '0230' covers roughly the north-eastern United States.
--
-- The total is aliased `total_tests` rather than `tests` on purpose. An alias in the SELECT list
-- is visible to the other expressions in it and takes precedence over a column of the same name,
-- so `... AS tests` would redefine `tests` as the formatted string and leave the weighting above
-- multiplying a UInt32 by it.
SELECT quarter_start,
       round(sum(avg_d_kbps * tests) / sum(tests) / 1000, 1) AS download_mbps,
       count() AS tiles,
       formatReadableQuantity(sum(tests)) AS total_tests
FROM ookla_performance
WHERE type = 'fixed' AND quadkey LIKE '0230%'
GROUP BY quarter_start
ORDER BY quarter_start;
