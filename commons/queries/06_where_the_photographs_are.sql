-- The 49 million geotagged files, by country and then as a one-degree grid.
--
-- What this maps is where photographers with an interest in Wikimedia have been, which is not
-- the same as where anything is. Germany alone has more geotagged files than the whole of
-- Africa, and the reason is Wiki Loves Monuments and the German heritage registers rather than
-- anything about the places.
--
-- `globe` is worth the filter. Commons holds coordinates on Mars, the Moon and Titan, and
-- without it they land in the Gulf of Guinea along with the rows whose longitude is a
-- genuine zero.
SELECT country,
       count() AS files,
       countIf(is_primary) AS primary_coords,
       uniqExact(type) AS kinds,
       round(avg(latitude), 2) AS mean_lat,
       round(avg(longitude), 2) AS mean_lon
FROM commons_geotags
WHERE globe = 'earth' AND country != ''
GROUP BY country
ORDER BY files DESC
LIMIT 30;
