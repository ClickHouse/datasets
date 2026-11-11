-- The other three Trends pages in one table: where each gas is now, where it was ten years
-- earlier, and how fast it grew last year. CO2 is in ppm, methane and nitrous oxide in ppb,
-- SF6 - almost all of it from electrical switchgear - in ppt, which is why the percentages
-- are the column to compare.
SELECT
    m.gas AS gas,
    any(m.unit) AS unit,
    min(m.month) AS since,
    argMax(m.average, m.month) AS now,
    argMaxIf(m.average, m.month, m.month <= l.last - INTERVAL 10 YEAR) AS ten_years_earlier,
    round(100 * (now / ten_years_earlier - 1), 1) AS pct_in_ten_years,
    any(a.growth) AS growth_last_year
FROM noaa_gml_monthly AS m
INNER JOIN (SELECT gas, max(month) AS last FROM noaa_gml_monthly WHERE site = 'global' GROUP BY gas) AS l
    ON l.gas = m.gas
INNER JOIN (SELECT gas, argMax(growth, year) AS growth FROM noaa_gml_annual WHERE site = 'global' GROUP BY gas) AS a
    ON a.gas = m.gas
WHERE m.site = 'global'
GROUP BY m.gas
ORDER BY m.gas;
