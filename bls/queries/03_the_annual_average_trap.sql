-- The one mistake everybody makes with this dataset, and where exactly it bites.
--
-- A monthly BLS series carries thirteen periods a year: M01 to M12, and M13, which is the annual
-- average. They are rows of the same series in the same table. Quarterly series do the same with
-- Q05 and semi-annual ones with S03.
--
-- The subtle part is that an *average* survives it - M13 is usually exactly the mean of the
-- twelve months, so including it does not move the mean. What does not survive is anything that
-- counts or sums: a yearly total is 8.3% too high, a count of observations is 13 rather than 12,
-- and a join on year matches one extra row. That is worse than an obvious error, because the
-- numbers stay plausible.
--
-- `date IS NOT NULL` is the short way to exclude them; this shows it both ways.
SELECT
    year,
    count() AS rows_all,
    countIf(date IS NOT NULL) AS rows_real,
    round(sum(value), 1) AS sum_all,
    round(sumIf(value, date IS NOT NULL), 1) AS sum_real,
    round((sum(value) / sumIf(value, date IS NOT NULL) - 1) * 100, 1) AS overstated_pct,
    round(avg(value), 3) AS mean_all,
    round(avgIf(value, date IS NOT NULL), 3) AS mean_real
FROM bls_observations
WHERE series_id = 'CUUR0000SA0' AND year BETWEEN 2019 AND 2025
GROUP BY year
ORDER BY year;
