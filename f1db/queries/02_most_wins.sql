-- The drivers with the most wins, and how long they took to get them.
SELECT d.full_name AS driver,
       countIf(res.position_number = 1) AS wins,
       count() AS starts,
       round(100 * countIf(res.position_number = 1) / count(), 1) AS win_pct,
       min(r.year) AS first_season,
       max(r.year) AS last_season
FROM f1db_race_results AS res
INNER JOIN f1db_races AS r ON r.id = res.race_id
INNER JOIN f1db_drivers AS d ON d.id = res.driver_id
GROUP BY driver
HAVING wins > 0
ORDER BY wins DESC
LIMIT 25;
