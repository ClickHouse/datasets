-- How the network grew: reference monitors against air sensors reporting PM2.5, by year.
SELECT toYear(m.datetime) AS year,
       uniqExactIf(m.location_id, l.is_monitor) AS reference_monitors,
       uniqExactIf(m.location_id, NOT l.is_monitor) AS air_sensors
FROM openaq_measurements AS m
INNER JOIN (SELECT id, is_monitor FROM openaq_locations) AS l ON l.id = m.location_id
WHERE m.parameter = 'pm25'
GROUP BY year ORDER BY year;
