-- Share of fires detected at night per country (industrial flares and volcanoes burn at night too).
SELECT country, count() AS detections, round(countIf(daynight = 'N') / count() * 100, 1) AS night_percent FROM firms GROUP BY country HAVING detections > 100000 ORDER BY night_percent DESC LIMIT 1000;
