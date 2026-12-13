-- Busiest places by low-altitude traffic: geohash cells (precision 4, ~40 km) with the most positions below 3000 ft.
SELECT geohashEncode(lon, lat, 4) AS cell, uniq(icao) AS aircraft, count() * 10 AS positions_estimate FROM planes_sample10 WHERE date >= today() - 7 AND altitude BETWEEN 0 AND 3000 GROUP BY cell ORDER BY aircraft DESC LIMIT 1000;
