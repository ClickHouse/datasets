-- populated_places carries a population estimate and the rank that decides at which zoom a
-- label appears on a map. The largest place Natural Earth knows in each country, at 10m.
SELECT properties['ADM0NAME'] AS country,
       name,
       properties['POP_MAX']::Float64 AS population,
       round((geom::Point).1, 2) AS lon, round((geom::Point).2, 2) AS lat
FROM natural_earth
WHERE scale = '10m' AND layer = 'populated_places' AND properties['POP_MAX'] != ''
ORDER BY population DESC
LIMIT 1 BY country
LIMIT 25;
