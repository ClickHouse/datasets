-- The worst days for PM2.5 anywhere in the last year: daily means per location, local calendar day.
SELECT location_id, any(location) AS name, toDate(datetime + INTERVAL utc_offset MINUTE) AS local_day,
       round(avg(value)) AS pm25_ugm3, count() AS hours, round(any(lat), 3) AS lat, round(any(lon), 3) AS lon
FROM openaq_measurements
WHERE parameter = 'pm25' AND datetime >= now() - INTERVAL 1 YEAR AND value BETWEEN 0 AND 2000
GROUP BY location_id, local_day HAVING hours >= 18
ORDER BY pm25_ugm3 DESC LIMIT 1000;
