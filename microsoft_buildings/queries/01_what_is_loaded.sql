-- Coverage so far: buildings and total roof area by region, biggest first.
SELECT country,
       count() AS buildings,
       round(sum(area_m2) / 1e6, 1) AS total_roof_km2,
       round(median(area_m2), 1) AS median_m2,
       countIf(height IS NOT NULL) AS with_height,
       countIf(confidence IS NOT NULL) AS with_confidence
FROM microsoft_buildings
GROUP BY country
ORDER BY buildings DESC
LIMIT 1000;
