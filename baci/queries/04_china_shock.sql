-- The China shock, measured. China's share of world exports in each HS chapter, 1995 against
-- the latest year - the chapters at the top are where the shift was largest.
WITH 156 AS china
SELECT substring(product, 1, 2) AS chapter,
       round(100 * sumIf(value, exporter = china AND year = 1995) / nullIf(sumIf(value, year = 1995), 0), 1) AS china_pct_1995,
       round(100 * sumIf(value, exporter = china AND year = 2023) / nullIf(sumIf(value, year = 2023), 0), 1) AS china_pct_2023,
       round(china_pct_2023 - china_pct_1995, 1) AS change
FROM baci
WHERE year IN (1995, 2023)
GROUP BY chapter
HAVING sumIf(value, year = 2023) > 1e7
ORDER BY change DESC
LIMIT 20;
