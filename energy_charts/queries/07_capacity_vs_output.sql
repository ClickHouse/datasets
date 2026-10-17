-- Capacity factors: what each technology actually produced against what was installed. Nuclear
-- and lignite run flat out, wind runs a quarter to a third of the time, and solar in Germany
-- manages about eleven percent of its nameplate over a year.
--
-- Note the join on year: installed_power labels a year by its END, so capacity for 2024 is what
-- stood on 2024-12-31 and the output beside it is the whole of 2024.
SELECT g.series AS technology,
       round(avg(c.value), 1) AS mean_capacity_gw,
       round(sum(g.value) / 4e6, 1) AS twh,          -- quarter-hourly MW -> TWh
       round(100 * (sum(g.value) / 4) / (avg(c.value) * 1000 * 8760), 1) AS capacity_factor_pct
FROM energy_charts g
INNER JOIN energy_charts_installed c
    ON c.country = g.country AND toYear(c.period) = toYear(g.time) AND c.series = g.series
WHERE g.country = 'de' AND c.time_step = 'yearly' AND toYear(g.time) = 2024 AND c.value > 0
GROUP BY technology
HAVING twh > 1
ORDER BY capacity_factor_pct DESC;
