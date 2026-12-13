-- The highest named places with a surveyed elevation.
--
-- `elevation` rather than `dem`: elevation is a surveyed figure present for 5% of places, while
-- dem is sampled from a terrain model for everything and uses -9999 for "no data", which would
-- otherwise come back as the deepest place on Earth.
SELECT g.name, c.country_name, g.elevation, g.feature_code, f.name AS kind
FROM geonames AS g
INNER JOIN geonames_countries AS c ON c.iso = g.country_code
LEFT JOIN geonames_feature_codes AS f
       ON f.feature_class = g.feature_class AND f.feature_code = g.feature_code
WHERE g.elevation IS NOT NULL
ORDER BY g.elevation DESC
LIMIT 1000;
