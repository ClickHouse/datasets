-- The largest footprints in the country.
--
-- The top of this list is not skyscrapers - a tower is tall, not wide. It is assembly plants,
-- distribution warehouses and aircraft factories, the buildings that need floor more than they
-- need height, which is why `height` here is mostly unremarkable.
SELECT address, city, state,
       occupancy,
       round(area_m2) AS area_m2,
       round(height, 1) AS height_m,
       round(lat, 4) AS lat, round(lon, 4) AS lon
FROM usa_structures
WHERE area_m2 IS NOT NULL
ORDER BY area_m2 DESC
LIMIT 1000;
