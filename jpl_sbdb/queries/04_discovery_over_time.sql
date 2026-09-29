-- When we found them. `first_obs` is the earliest observation in the orbit fit, so this is roughly
-- the discovery date - and it traces the surveys: photographic plates, then CCDs, then the dedicated
-- near-Earth surveys from the late 1990s.
SELECT
    year,
    count() AS bodies,
    countIf(neo) AS near_earth,
    bar(count(), 0, 120000, 45) AS chart
FROM (
    SELECT toYear(first_obs) AS year, neo
    FROM jpl_sbdb_bodies
    WHERE first_obs > toDate32('1890-01-01')
)
GROUP BY year ORDER BY year;
