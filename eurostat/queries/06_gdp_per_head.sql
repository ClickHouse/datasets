-- GDP per head across Europe, and how the ranking has changed since 2000.
--
-- `NAMA_10_PC` publishes the per-capita aggregates directly, which avoids dividing one dataset
-- by another and getting the population definitions wrong. `CP_EUR_HAB` is current euro per
-- inhabitant; `CLV10_EUR_HAB` would be chained volumes, for growth rather than levels.
SELECT
    c.label AS country,
    round(anyIf(o.value, toYear(o.date) = 2000)) AS eur_2000,
    round(anyIf(o.value, toYear(o.date) = 2024)) AS eur_2024,
    round((anyIf(o.value, toYear(o.date) = 2024) / anyIf(o.value, toYear(o.date) = 2000) - 1) * 100) AS change_pct
FROM eurostat_observations AS o
INNER JOIN eurostat_series AS s ON s.dataset = o.dataset AND s.series = o.series
INNER JOIN eurostat_codes AS c ON c.dimension = 'geo' AND c.code = s.dims['geo']
WHERE o.dataset = 'NAMA_10_PC'
  AND s.dims['unit'] = 'CP_EUR_HAB' AND s.dims['na_item'] = 'B1GQ'
  AND length(s.dims['geo']) = 2 AND o.value IS NOT NULL
GROUP BY country
HAVING eur_2000 > 0 AND eur_2024 > 0
ORDER BY eur_2024 DESC
LIMIT 35;
