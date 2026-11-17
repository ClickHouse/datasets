-- What shapes the collection is made of, and why `geometry_type` is a column rather than
-- something you could work out from the data.
--
-- A `Geometry` is a union by shape, not a tagged one: a Polygon and a MultiLineString are both
-- stored as an array of arrays of points and read back identically. Without this column there is
-- no way to tell the two rings of a lake from two separate rivers.
SELECT geometry_type, count() AS features, uniqExact(layer) AS layers
FROM natural_earth
GROUP BY geometry_type
ORDER BY features DESC;
