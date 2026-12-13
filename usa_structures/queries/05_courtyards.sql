-- The buildings with holes in them, which is the reason this table keeps full MultiPolygons.
--
-- A hole is a courtyard, a light well, or the gap inside a ring-shaped block. Keeping only the
-- outer ring - as a simpler schema would - fills every one of them in, and the error is
-- largest exactly where it matters: the big institutional buildings that are mostly courtyard.
SELECT address, city, state, occupancy,
       length(footprint[1]) - 1 AS holes,
       round(area_m2) AS reported_area_m2,
       round(polygonAreaCartesian([footprint[1][1]]) * pow(111320.0, 2) * cos(lat * pi() / 180)) AS outer_ring_m2
FROM usa_structures
WHERE length(footprint[1]) > 2 AND area_m2 > 5000
ORDER BY holes DESC, area_m2 DESC
LIMIT 1000;
