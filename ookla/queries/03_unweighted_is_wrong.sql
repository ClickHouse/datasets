-- The same quarter averaged two ways. The unweighted number treats a tile with one test exactly
-- like a tile with forty thousand, and it is the most common mistake made with this dataset.
SELECT type,
       round(avg(avg_d_kbps) / 1000, 1) AS unweighted_mbps,
       round(sum(avg_d_kbps * tests) / sum(tests) / 1000, 1) AS weighted_mbps,
       round(quantileExactWeighted(0.5)(avg_d_kbps, tests) / 1000, 1) AS median_mbps,
       round(100 * countIf(tests = 1) / count(), 1) AS pct_tiles_with_one_test
FROM ookla_performance
WHERE quarter_start = (SELECT max(quarter_start) FROM ookla_performance)
GROUP BY type ORDER BY type;
