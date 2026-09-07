-- What San Francisco reports most, and how often it is resolved.
SELECT category, count() AS incidents,
       round(100 * countIf(resolution NOT IN ('', 'Open or Active', 'None')) / count(), 1) AS pct_resolved
FROM sfpd_incidents
WHERE category != ''
GROUP BY category
ORDER BY incidents DESC
LIMIT 25;
