-- What the package covers: every country, what it reports, and over what period.
SELECT country, zone, variable, count() AS hours,
       min(time) AS first, max(time) AS last
FROM opsd
GROUP BY country, zone, variable
ORDER BY country, zone, variable;
