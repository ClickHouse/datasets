-- The largest cities on Earth, with their country and region spelled out.
--
-- Note `population > 0`: the column is 0 for 96% of places and means "not recorded", so without
-- this the ordering is fine but any average or minimum over it is meaningless.
--
-- Note also how the region joins - on the composite `country.admin1`, not on admin1_code alone,
-- which would match every country's region 13 at once.
SELECT g.name,
       c.country_name,
       a.name AS region,
       g.population,
       round(g.latitude, 2) AS lat,
       round(g.longitude, 2) AS lon
FROM geonames AS g
INNER JOIN geonames_countries AS c ON c.iso = g.country_code
LEFT JOIN geonames_admin_divisions AS a
       ON a.level = 1 AND a.code = concat(g.country_code, '.', g.admin1_code)
WHERE g.feature_class = 'P' AND g.population > 0
ORDER BY g.population DESC
LIMIT 1000;
