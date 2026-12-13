-- Who acts on whom. One row per directed country pair, with how conflictual the relationship
-- reads on average - the classic GDELT question.
SELECT actor1_country_code AS actor, actor2_country_code AS target,
       formatReadableQuantity(count()) AS events,
       round(avg(goldstein_scale), 2) AS avg_goldstein,
       round(100 * countIf(quad_class IN (3,4)) / count(), 1) AS pct_conflict
FROM gdelt_events
WHERE actor1_country_code != '' AND actor2_country_code != ''
  AND actor1_country_code != actor2_country_code AND goldstein_scale IS NOT NULL
GROUP BY actor, target HAVING count() > 50000
ORDER BY avg_goldstein ASC LIMIT 1000;
