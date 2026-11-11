-- World production of the twenty biggest crops, 1961 against last year.
--
-- `area = 'World'` is FAO's own aggregate, not a sum of this table - see
-- 04_the_aggregate_trap.sql for why that matters. `element = 'Production'` is essential: the
-- same item also carries 'Area harvested' in hectares and 'Yield' in hundred grams per hectare,
-- in the same `value` column.
SELECT
    item,
    round(anyIf(value, year = 1961) / 1e6) AS mt_1961,
    round(argMax(value, year) / 1e6) AS mt_latest,
    max(year) AS latest_year,
    round((argMax(value, year) / anyIf(value, year = 1961) - 1) * 100) AS growth_pct
FROM faostat_observations
WHERE dataset = 'QCL' AND area = 'World' AND element = 'Production' AND unit = 't'
GROUP BY item
HAVING mt_1961 > 10
ORDER BY mt_latest DESC
LIMIT 20;
