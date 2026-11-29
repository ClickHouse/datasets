-- Mining land by latitude band, in the 2022 map: a quick picture of where on the globe extraction sits.
SELECT floor(lat / 10) * 10 AS lat_band,
       round(sum(area_km2)) AS km2,
       count() AS polygons,
       bar(sum(area_km2), 0, 30000, 50) AS chart
FROM mining_polygons
WHERE source = 'maus_v2'
GROUP BY lat_band
ORDER BY lat_band DESC;
