-- Why is_aggregate exists, shown rather than asserted.
--
-- The same sum, once over every country_code in the table and once over real economies only.
-- The naive figure is several times the population of the planet, because the World, each
-- region, each income group and each lending category are all rows here too.
SELECT
    sum(w.value)                                AS naive_total,
    sumIf(w.value, NOT c.is_aggregate)          AS countries_only,
    anyIf(w.value, w.country_code = 'WLD')      AS world_aggregate,
    round(naive_total / countries_only, 1)      AS overcount_factor
FROM world_bank_wdi AS w
INNER JOIN world_bank_wdi_countries AS c USING (country_code)
WHERE w.indicator_code = 'SP.POP.TOTL' AND w.year = 2022;
