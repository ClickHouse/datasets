-- Industrial production since 1919, which is the longest monthly series in American economics.
--
-- G.17 indexes the physical output of manufacturing, mining and utilities on 2017 = 100 and goes
-- back further than the national accounts do. The decade averages show the Depression, the war,
-- the long post-war expansion, and the fact that output in the 2010s barely exceeded 2007.
--
-- `day(date) >= 28` is not needed and is not here - but note that these dates are the **last**
-- day of the month, which is the opposite of the convention in [`bls`](../bls/). See
-- 08_joining_bls.sql.
SELECT
    intDiv(toYear(date), 10) * 10 AS decade,
    round(avg(value), 1) AS mean_index,
    round(min(value), 1) AS trough,
    round(max(value), 1) AS peak
FROM frb_observations
WHERE series = 'IP.B50001.S' AND value IS NOT NULL
GROUP BY decade
ORDER BY decade;
