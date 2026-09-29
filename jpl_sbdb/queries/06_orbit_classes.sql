-- How the catalog divides up, and how little of it has ever been measured physically.
SELECT
    class,
    count() AS bodies,
    countIf(neo) AS near_earth,
    countIf(diameter IS NOT NULL) AS with_measured_diameter,
    round(100 * countIf(diameter IS NOT NULL) / count(), 2) AS pct_measured,
    round(avg(a), 2) AS mean_semi_major_axis_au
FROM jpl_sbdb_bodies GROUP BY class ORDER BY bodies DESC;
