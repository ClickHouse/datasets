-- Where the world's mining land is: mapped mining area by country in the 2022 map, with the 2020 map beside it.
SELECT v2.country,
       round(v2.km2) AS km2_2022, round(v1.km2) AS km2_2020,
       v2.polygons AS polygons_2022,
       round(100 * v2.km2 / sum(v2.km2) OVER (), 1) AS pct_of_world,
       bar(v2.km2, 0, max(v2.km2) OVER (), 40) AS chart
FROM (SELECT country, sum(area_km2) AS km2, count() AS polygons FROM mining_polygons WHERE source = 'maus_v2' GROUP BY country) AS v2
LEFT JOIN (SELECT country, sum(area_km2) AS km2 FROM mining_polygons WHERE source = 'maus_v1' GROUP BY country) AS v1 USING (country)
ORDER BY km2_2022 DESC
LIMIT 1000;
