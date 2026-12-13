-- The layer most people came for. Every attribute is a string because the 206 layers do not
-- agree on types, so numbers are cast at the point of use.
SELECT properties['ADM0_A3'] AS iso3,
       name,
       properties['CONTINENT'] AS continent,
       properties['POP_EST']::Float64 AS population,
       round(properties['GDP_MD']::Float64 / 1000, 1) AS gdp_bn_usd,
       length(geom) AS polygons
FROM natural_earth
WHERE scale = '110m' AND layer = 'admin_0_countries'
ORDER BY population DESC
LIMIT 1000;
