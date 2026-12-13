-- The names that are not unique: how many distinct places share each name worldwide.
-- This is why a gazetteer lookup needs a country or a bounding box, and why geocoders are hard.
SELECT name,
       count() AS places,
       uniqExact(country_code) AS countries,
       groupArrayDistinct(10)(country_code) AS some_countries
FROM geonames
WHERE feature_class = 'P' AND name != ''
GROUP BY name
ORDER BY places DESC
LIMIT 1000;
