-- The tallest structures in the database.
--
-- `height` is the structure, so the top of this list is towers, chimneys and cathedral spires
-- rather than the buildings with the most floor. A footprint of a few hundred square metres
-- next to a height of two hundred is a chimney; one of several thousand is an office tower.
SELECT country,
       round(height, 1) AS height_m,
       round(area_m2) AS footprint_m2,
       construction_year,
       type,
       round(lat, 4) AS lat,
       round(lon, 4) AS lon
FROM eubucco
WHERE height IS NOT NULL AND height < 400
ORDER BY height DESC
LIMIT 1000;
