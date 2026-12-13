-- The catalogue. 206 layers across three scales, and the attributes differ layer by layer, so
-- this is where to start: it is written by the loader from what it actually read.
SELECT scale, layer, geometry, features, length(property_keys) AS attributes,
       formatReadableSize(bytes) AS source_size
FROM natural_earth_layers FINAL
ORDER BY features DESC
LIMIT 1000;
