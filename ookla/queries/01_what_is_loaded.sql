-- Coverage: one row per access type, with the quarters and tiles held.
SELECT type, count() AS tile_quarters, uniqExact(quadkey) AS distinct_tiles,
       min(quarter_start) AS first_quarter, max(quarter_start) AS last_quarter,
       formatReadableQuantity(sum(tests)) AS total_tests
FROM ookla_performance GROUP BY type ORDER BY type;
