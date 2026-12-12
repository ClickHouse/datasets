-- The sport's oldest statistic: how often a car simply stopped. Reliability is the story of the
-- first fifty years - in 1960 more than half the field failed to finish, and by 2010 almost
-- nobody did.
SELECT r.year AS year,
       count() AS entries,
       countIf(res.position_number IS NULL) AS did_not_finish,
       round(100 * countIf(res.position_number IS NULL) / count(), 1) AS pct_dnf
FROM f1db_race_results AS res
INNER JOIN f1db_races AS r ON r.id = res.race_id
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'pct_dnf';
