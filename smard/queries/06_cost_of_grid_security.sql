-- What redispatch and other measures to keep the grid from overloading cost each operator, by year, in millions of euros.
SELECT toYear(month) AS year,
       region,
       round(sum(value) / 1e6, 1) AS million_eur,
       count() AS months
FROM smard_costs FINAL
WHERE series = 'network_security' AND region IN ('50Hertz', 'Amprion', 'TenneT', 'TransnetBW')
GROUP BY year, region
ORDER BY year, region;
