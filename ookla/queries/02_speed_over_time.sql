-- How fast the internet got, weighted by the number of tests behind each tile - which is the only
-- honest way to average this data, since most tiles hold a single measurement.
--
-- The total is `total_tests` and not `tests`: an alias is visible to the other expressions in
-- the same SELECT and takes precedence over a column of that name, so `... AS tests` would
-- leave the three weightings above multiplying a UInt32 by a formatted string.
SELECT quarter_start, type,
       round(sum(avg_d_kbps * tests) / sum(tests) / 1000, 1) AS download_mbps,
       round(sum(avg_u_kbps * tests) / sum(tests) / 1000, 1) AS upload_mbps,
       round(sum(avg_lat_ms * tests) / sum(tests), 1) AS idle_latency_ms,
       formatReadableQuantity(sum(tests)) AS total_tests
FROM ookla_performance
GROUP BY quarter_start, type
ORDER BY quarter_start, type;
