-- The best-served tiles that are not a statistical accident: at least 500 tests in the quarter.
SELECT round(tile_y, 3) AS lat, round(tile_x, 3) AS lon,
       round(avg_d_kbps / 1000) AS download_mbps, round(avg_u_kbps / 1000) AS upload_mbps,
       avg_lat_ms, tests, devices
FROM ookla_performance
WHERE type = 'fixed' AND quarter_start = (SELECT max(quarter_start) FROM ookla_performance)
  AND tests >= 500
ORDER BY avg_d_kbps DESC LIMIT 1000;
