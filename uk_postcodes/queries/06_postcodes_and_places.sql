-- The two gazetteers side by side: a postcode district against the GeoNames places inside its
-- bounding box. A crude spatial join, but it shows the two datasets are in the same coordinate
-- system and can be used together.
WITH 'SW1A' AS district
SELECT g.name, g.feature_code, round(g.latitude, 4) AS lat, round(g.longitude, 4) AS lon
FROM geonames AS g
WHERE g.country_code = 'GB'
  AND g.latitude  BETWEEN (SELECT min(latitude)  FROM uk_postcodes WHERE startsWith(postcode, district || ' '))
                      AND (SELECT max(latitude)  FROM uk_postcodes WHERE startsWith(postcode, district || ' '))
  AND g.longitude BETWEEN (SELECT min(longitude) FROM uk_postcodes WHERE startsWith(postcode, district || ' '))
                      AND (SELECT max(longitude) FROM uk_postcodes WHERE startsWith(postcode, district || ' '))
ORDER BY g.feature_class, g.name
LIMIT 25;
