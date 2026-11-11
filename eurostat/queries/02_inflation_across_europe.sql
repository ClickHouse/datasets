-- Harmonised inflation, every member state, since 2019.
--
-- The HICP is the one price index computed the same way in every country, which is what makes
-- comparison legitimate at all - and what the European Central Bank sets policy against.
-- `PRC_HICP_MANR` is the annual rate of change, so no differencing is needed here.
--
-- `coicop = 'CP00'` is all items. Without it you get the four hundred sub-indices as well, and
-- the average of "all items" and "bread and cereals" is not a number that means anything.
SELECT
    toStartOfYear(o.date) AS year,
    c.label AS country,
    round(avg(o.value), 1) AS inflation_pct
FROM eurostat_observations AS o
INNER JOIN eurostat_series AS s ON s.dataset = o.dataset AND s.series = o.series
INNER JOIN eurostat_codes AS c ON c.dimension = 'geo' AND c.code = s.dims['geo']
WHERE o.dataset = 'PRC_HICP_MANR'
  AND s.dims['coicop'] = 'CP00' AND s.dims['unit'] = 'RCH_A'
  AND length(s.dims['geo']) = 2 AND o.date >= '2019-01-01' AND o.value IS NOT NULL
GROUP BY year, country
ORDER BY year, inflation_pct DESC
LIMIT 60;
