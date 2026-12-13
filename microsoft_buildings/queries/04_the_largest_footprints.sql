-- The biggest roofs on Earth: factories, airport terminals, distribution centres, refinery
-- halls. A good sanity check on the derived area, and a reminder that the upper tail is real
-- rather than a parse error.
SELECT country,
       round(area_m2) AS area_m2,
       length(footprint) AS points,
       round(lat, 4) AS lat,
       round(lon, 4) AS lon
FROM microsoft_buildings
ORDER BY area_m2 DESC
LIMIT 1000;
