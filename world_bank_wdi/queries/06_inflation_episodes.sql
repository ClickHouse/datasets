-- Hyperinflations in the record: every country-year where consumer prices more than doubled.
-- A good smoke test of the panel, because these are events with names.
SELECT c.short_name AS country, w.year, round(w.value) AS inflation_pct
FROM world_bank_wdi AS w
INNER JOIN world_bank_wdi_countries AS c USING (country_code)
WHERE w.indicator_code = 'FP.CPI.TOTL.ZG' AND NOT c.is_aggregate AND w.value >= 100
ORDER BY w.value DESC
LIMIT 1000;
