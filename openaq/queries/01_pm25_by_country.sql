-- Mean PM2.5 over the last year by country, from reference monitors only: low-cost sensors read
-- high in humid air, and mixing the two moves a country's average by more than its trend does.
SELECT l.country, round(avg(m.value), 1) AS pm25_ugm3, uniqExact(m.location_id) AS monitors
FROM openaq_measurements AS m
INNER JOIN (SELECT id, country FROM openaq_locations WHERE is_monitor) AS l ON l.id = m.location_id
WHERE m.parameter = 'pm25' AND m.datetime >= now() - INTERVAL 1 YEAR AND m.value BETWEEN 0 AND 1000
GROUP BY l.country HAVING monitors >= 5
ORDER BY pm25_ugm3 DESC LIMIT 1000;
