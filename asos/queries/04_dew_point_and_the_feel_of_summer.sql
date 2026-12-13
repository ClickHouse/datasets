-- Which American cities are actually humid in July, by the only measure that captures it.
--
-- Relative humidity misleads because it falls as air warms; dew point does not. Above 21 C
-- a July afternoon feels oppressive whatever the thermometer says, and this orders the
-- network by how much of its summer sits there.
SELECT o.station AS station,
       any(s.name) AS name,
       any(s.state) AS state,
       round(avg(o.dwpc), 1) AS mean_july_dewpoint_c,
       round(100.0 * countIf(o.dwpc > 21) / count(), 1) AS pct_oppressive,
       round(avg(o.tmpc), 1) AS mean_july_temp_c
FROM asos_observations AS o
INNER JOIN asos_stations AS s ON s.station = o.station
WHERE o.dwpc IS NOT NULL AND o.tmpc IS NOT NULL
  AND toMonth(o.valid) = 7 AND toYear(o.valid) >= 2000 AND s.country = 'US'
GROUP BY o.station
HAVING count() > 20000
ORDER BY mean_july_dewpoint_c DESC
LIMIT 1000;
