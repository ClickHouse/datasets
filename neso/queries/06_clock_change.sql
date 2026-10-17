-- The two days of the year that break every naive timestamp. A settlement day is the LOCAL day,
-- so the morning the clocks go forward has 46 settlement periods and the morning they go back has
-- 50 - and the 50-period day really is an hour longer, which is what the last column shows.
--
-- This is why `time` is computed as midnight London plus (period - 1) half hours rather than
-- pasted together from a wall clock.
SELECT settlement_date,
       uniqExact(settlement_period) AS periods,
       min(time) AS first_utc,
       max(time) AS last_utc,
       (max(time) - min(time)) / 3600 AS hours_spanned
FROM neso_demand
WHERE series = 'ND'
GROUP BY settlement_date
HAVING periods != 48
ORDER BY settlement_date;
