-- Everything inside a bounding box, which is what the Morton sort key is for: this reads a few
-- contiguous ranges rather than scanning the world.
--
-- Central Tokyo. Swap the box for anywhere else.
SELECT count() AS buildings,
       round(sum(area_m2) / 1e6, 2) AS roof_km2,
       round(median(area_m2), 1) AS median_m2,
       round(sum(area_m2) / ((0.20 * 111320 * cos(35.68 * pi() / 180)) * (0.15 * 111320)) * 100, 1) AS pct_of_land_covered
FROM microsoft_buildings
WHERE lat BETWEEN 35.60 AND 35.75 AND lon BETWEEN 139.65 AND 139.85;
