-- Capacity factors: how much of the installed capacity each technology used on average in 2025, by control area.
SELECT g.region AS region,
       g.series AS technology,
       round(c.value) AS installed_mw,
       round(100 * g.mwh / (c.value * 8760), 1) AS capacity_factor_percent
FROM
(
    SELECT region, series, sum(value) AS mwh
    FROM smard FINAL
    WHERE category = 'actual_generation' AND region IN ('50Hertz', 'Amprion', 'TenneT', 'TransnetBW')
      AND toYear(time, 'Europe/Berlin') = 2025
    GROUP BY region, series
) AS g
INNER JOIN (SELECT region, series, value FROM smard_capacity FINAL WHERE year = '2025-01-01' AND value > 0) AS c
    ON g.region = c.region AND g.series = c.series
ORDER BY region, capacity_factor_percent DESC;
