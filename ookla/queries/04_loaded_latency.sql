-- Latency under load against latency at rest: the gap is bufferbloat, and it is what people
-- actually feel. Only measurable from 2022Q3, which is when Ookla began publishing it.
SELECT quarter_start, type,
       round(sum(avg_lat_ms * tests) / sum(tests), 1) AS idle_ms,
       round(sum(avg_lat_down_ms * tests) / sum(tests), 1) AS loaded_down_ms,
       round(sum(avg_lat_up_ms * tests) / sum(tests), 1) AS loaded_up_ms
FROM ookla_performance
WHERE avg_lat_down_ms IS NOT NULL
GROUP BY quarter_start, type ORDER BY quarter_start, type;
