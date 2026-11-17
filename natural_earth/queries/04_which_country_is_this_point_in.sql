-- Point-in-polygon against country outlines: the join Natural Earth exists to make possible
-- without downloading the planet.
--
-- `geom::MultiPolygon` is not optional. A `Geometry` column indexes like an array - `geom[1]` is
-- its first polygon - but higher-order functions refuse it outright ("Argument 2 of function
-- arrayExists must be Array. Found Geometry instead"), so the cast is what lets arrayExists walk
-- the parts. And walking them is necessary: France is three polygons and metropolitan France is
-- not the first, so checking `geom[1]` alone finds nothing.
WITH places AS (
    SELECT arrayJoin([('Paris', (2.33, 48.86)), ('Tokyo', (139.69, 35.69)),
                      ('Nairobi', (36.82, -1.29)), ('Ushuaia', (-68.30, -54.80))]) AS p
)
SELECT p.1 AS place, c.name AS country, c.properties['CONTINENT'] AS continent
FROM places
CROSS JOIN (SELECT name, properties, geom FROM natural_earth
            WHERE scale = '50m' AND layer = 'admin_0_countries') AS c
WHERE arrayExists(poly -> pointInPolygon(p.2, poly), c.geom::MultiPolygon)
ORDER BY place;
