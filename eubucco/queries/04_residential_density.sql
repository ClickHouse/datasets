-- Where Europe's residential floor space is, to the nearest tenth of a degree.
--
-- A tenth of a degree is about 11 km north-south, so each row is a city-sized cell. Ordering
-- by residential footprint rather than building count finds the dense apartment cities -
-- Paris, Barcelona, Vienna - ahead of the sprawling ones with more but smaller buildings.
SELECT round(lat, 1) AS lat,
       round(lon, 1) AS lon,
       any(country) AS country,
       count() AS buildings,
       countIf(type = 'residential') AS residential,
       round(sum(if(type = 'residential', area_m2, 0)) / 1e6, 2) AS residential_km2,
       round(avg(height), 1) AS mean_height_m
FROM eubucco
WHERE type != ''
GROUP BY lat, lon
HAVING buildings > 20000
ORDER BY residential_km2 DESC
LIMIT 1000;
