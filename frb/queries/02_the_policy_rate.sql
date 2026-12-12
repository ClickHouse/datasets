-- The federal funds effective rate, every business day since July 1954, by year.
--
-- Seventy years of American monetary policy in twenty lines of output: 20% under Volcker in
-- 1981, zero from 2009 to 2015, zero again in 2020, and the fastest rise on record in 2022-23.
--
-- `date IS NOT NULL` is not needed here - this dataset has no aggregate periods, unlike
-- [`bls`](../bls/) - but `value IS NOT NULL` is, because a day the Board did not publish carries
-- a status of 'ND' and a NULL.
SELECT
    toYear(date) AS year,
    round(min(value), 2) AS low,
    round(avg(value), 2) AS mean,
    round(max(value), 2) AS high,
    count() AS days
FROM frb_observations
WHERE series = 'RIFSPFF_N.B' AND value IS NOT NULL
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'low, mean, high';
