-- Built density on a coarse grid: roof area per cell, which is the quantity most often wanted
-- from footprints and cannot be had from building counts alone.
--
-- Rounding the coordinates is a cheap way to bin; for anything serious use the Morton key or a
-- proper projection, because a degree of longitude is not a constant distance.
SELECT round(lat, 1) AS lat_bin,
       round(lon, 1) AS lon_bin,
       count() AS buildings,
       round(sum(area_m2) / 1e6, 2) AS roof_km2
FROM microsoft_buildings
GROUP BY lat_bin, lon_bin
ORDER BY roof_km2 DESC
LIMIT 1000;
