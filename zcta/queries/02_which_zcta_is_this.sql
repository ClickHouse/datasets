-- Which ZIP Code Tabulation Area is a point in?
--
-- The question the geometry is here for. The Empire State Building is at 350 Fifth Avenue,
-- and 10001 is the right answer.
--
-- `pointInPolygon` takes the MultiPolygon directly, so there is nothing to parse and no
-- extension to install. It is a scan - there is no spatial index - but one vintage is 33,000
-- rows, so the whole country costs about as much as reading a small table.
SELECT zcta,
       round(land_m2 / 1e6, 2) AS land_km2,
       lat AS internal_lat,
       lon AS internal_lon
FROM zcta
WHERE vintage = (SELECT max(vintage) FROM zcta)
  AND pointInPolygon((-73.9857, 40.7484), geom);
