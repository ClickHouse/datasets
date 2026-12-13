-- The footprint size distribution by region. The interesting thing here is how different the
-- median building is between places - a Nigerian compound against a Japanese house against an
-- American suburb - which is exactly what a centroid-only dataset cannot tell you.
SELECT country,
       count() AS buildings,
       round(quantile(0.10)(area_m2)) AS p10_m2,
       round(quantile(0.50)(area_m2)) AS median_m2,
       round(quantile(0.90)(area_m2)) AS p90_m2,
       round(quantile(0.999)(area_m2)) AS p999_m2
FROM microsoft_buildings
GROUP BY country
HAVING buildings > 1000000
ORDER BY median_m2 DESC
LIMIT 1000;
