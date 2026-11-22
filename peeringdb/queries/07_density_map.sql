-- Where the data is, drawn by the server as a PNG: a density map of all peeringdb organizations.
--
--     clickhouse client --database datasets --queries-file 07_density_map.sql > density.png
--
-- The canvas is fitted to the data's own bounding box, so a global dataset draws the world and a
-- city one draws the city; nothing has to be known about the extent in advance. Each pixel is a
-- count of rows falling in it. The box is padded to the canvas's shape rather than stretched to
-- it, so the geometry is not sheared.
--
-- The brightness is normalised against the 99.5th percentile rather than the maximum, and raised
-- to a fractional power. One city can hold more rows than a whole continent, and scaling against
-- it leaves everything else black - the first version of this drew an almost empty frame.
WITH 1200 AS w, 600 AS h,
     (SELECT (min(latitude), max(latitude), min(longitude), max(longitude)) FROM peeringdb_organizations
      WHERE latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180 AND (latitude != 0 OR longitude != 0)) AS box,
     -- The box is padded to the canvas's shape rather than stretched to it. Fitting a nearly
     -- square city into a 2:1 frame by scaling each axis independently shears the streets;
     -- padding the shorter side leaves the geometry alone and puts empty space beside it.
     -- `squeeze` is the convergence of the meridians: a degree of longitude is cos(latitude)
     -- as long as a degree of latitude, which is what keeps a city from looking stretched
     -- sideways. At the equator it is 1 and the whole correction disappears.
     (box.1 + box.2) / 2 AS lat_mid, (box.3 + box.4) / 2 AS lon_mid,
     greatest(cos(lat_mid * pi() / 180), 0.01) AS squeeze,
     greatest(box.2 - box.1, 1e-9) AS lat_span,
     greatest((box.4 - box.3) * squeeze, 1e-9) AS lon_span,
     greatest(lat_span, lon_span * h / w) AS fit_lat,
     fit_lat * w / h / squeeze AS fit_lon,
     lat_mid - fit_lat / 2 AS lat0, lat_mid + fit_lat / 2 AS lat1,
     lon_mid - fit_lon / 2 AS lon0, lon_mid + fit_lon / 2 AS lon1,
     grid AS
     (
         SELECT toUInt16(least(w - 1, greatest(0, floor((longitude - lon0) / (lon1 - lon0) * w)))) AS x,
                toUInt16(least(h - 1, greatest(0, floor((lat1 - latitude) / (lat1 - lat0) * h)))) AS y,
                count() AS c
         FROM peeringdb_organizations
         WHERE latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180 AND (latitude != 0 OR longitude != 0)
         GROUP BY x, y
     ),
     -- The grid is collected into one array so that it is built ONCE. A `WITH` subquery is
     -- inlined, not materialised, so reading `grid` twice - for the cells and for the
     -- percentile - reads the table twice, which on the larger datasets here is minutes.
     cells AS (SELECT groupArray((x, y, c)) AS a, quantile(0.995)(c) AS top FROM grid)
SELECT p.1 AS x, p.2 AS y,
       toUInt8(255 * least(1., v * 2.2)) AS r,
       toUInt8(255 * least(1., greatest(0., v * 2.2 - 0.55))) AS g,
       toUInt8(255 * least(1., greatest(0., v * 2.2 - 1.30))) AS b
FROM (SELECT arrayJoin(a) AS p, pow(least(1., p.3 / top), 0.45) AS v FROM cells)
SETTINGS output_format_image_width = 1200, output_format_image_height = 600
FORMAT PNG;
