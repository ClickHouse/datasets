-- Monthly mean PM2.5 in the Stuttgart area (where the project started) from SDS011 sensors.
SELECT toStartOfMonth(timestamp) AS month, round(avg(P2), 1) AS pm25, uniq(sensor_id) AS sensors FROM sensors WHERE sensor_type = 'SDS011' AND lat BETWEEN 48.7 AND 48.85 AND lon BETWEEN 9.1 AND 9.3 AND P2 BETWEEN 0 AND 500 GROUP BY month ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'pm25';
