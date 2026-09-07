-- Where reports come from, for the years the current dataset labels neighbourhoods.
SELECT neighborhood, count() AS incidents, uniqExact(category) AS categories,
       round(avg(toHour(time)), 1) AS mean_hour
FROM sfpd_incidents
WHERE neighborhood != ''
GROUP BY neighborhood
ORDER BY incidents DESC
LIMIT 25;
