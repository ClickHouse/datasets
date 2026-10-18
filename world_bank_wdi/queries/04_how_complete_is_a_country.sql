-- Coverage is not uniform, and a panel regression silently drops whatever is missing.
--
-- For a handful of headline indicators, how many of the last thirty years each country actually
-- reports. The bottom of this list is where "no significant effect" often comes from.
SELECT c.short_name,
       c.income_group,
       countIf(w.indicator_code = 'NY.GDP.PCAP.KD') AS gdp_years,
       countIf(w.indicator_code = 'SP.DYN.LE00.IN') AS life_exp_years,
       countIf(w.indicator_code = 'SE.XPD.TOTL.GD.ZS') AS edu_spend_years,
       countIf(w.indicator_code = 'FP.CPI.TOTL.ZG') AS inflation_years
FROM world_bank_wdi AS w
INNER JOIN world_bank_wdi_countries AS c USING (country_code)
WHERE NOT c.is_aggregate
  AND w.year BETWEEN toYear(now()) - 30 AND toYear(now())
  AND w.indicator_code IN ('NY.GDP.PCAP.KD', 'SP.DYN.LE00.IN', 'SE.XPD.TOTL.GD.ZS', 'FP.CPI.TOTL.ZG')
GROUP BY c.short_name, c.income_group
ORDER BY gdp_years + life_exp_years + edu_spend_years + inflation_years
LIMIT 25;
