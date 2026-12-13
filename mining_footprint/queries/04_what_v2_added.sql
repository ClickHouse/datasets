-- What the second version added: mining land per country that the 2020 map did not have,
-- mostly artisanal and small-scale mining in the tropics.
SELECT country,
       round(sumIf(area_km2, source = 'maus_v2') - sumIf(area_km2, source = 'maus_v1')) AS added_km2,
       countIf(source = 'maus_v2') - countIf(source = 'maus_v1') AS added_polygons,
       round(sumIf(area_km2, source = 'maus_v1')) AS km2_2020,
       round(sumIf(area_km2, source = 'maus_v2')) AS km2_2022
FROM mining_polygons
WHERE source IN ('maus_v1', 'maus_v2')
GROUP BY country
ORDER BY added_km2 DESC
LIMIT 1000;
