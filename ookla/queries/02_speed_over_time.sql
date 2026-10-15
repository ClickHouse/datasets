-- How fast the internet got, weighted by the number of tests behind each tile - which is the only
-- honest way to average this data, since most tiles hold a single measurement.
SELECT quarter_start, type,
       round(sum(avg_d_kbps * tests) / sum(tests) / 1000, 1) AS download_mbps,
       round(sum(avg_u_kbps * tests) / sum(tests) / 1000, 1) AS upload_mbps,
       round(sum(avg_lat_ms * tests) / sum(tests), 1) AS idle_latency_ms,
       formatReadableQuantity(sum(tests)) AS tests
FROM ookla_performance GROUP BY quarter_start, type ORDER BY quarter_start, type;
