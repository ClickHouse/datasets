-- Fireworks: PM10 by minute across Germany around New Year's Eve.
SELECT toStartOfFiveMinutes(timestamp) AS t, round(avg(P1), 1) AS pm10 FROM sensors WHERE sensor_type = 'SDS011' AND timestamp BETWEEN '2022-12-31 18:00:00' AND '2023-01-01 06:00:00' AND lat BETWEEN 47 AND 55 AND lon BETWEEN 6 AND 15 AND P1 BETWEEN 0 AND 2000 GROUP BY t ORDER BY t
FORMAT Chart;
