-- Where the speed tests are, drawn by the server as a PNG: a density map of every test Ookla has
-- published, weighted by how many were taken in each tile.
--
--     clickhouse client --database datasets --queries-file 07_density_map.sql > density.png
--
-- The canvas is fitted to the data's own bounding box, so nothing has to be known about the
-- extent in advance. The box is padded to the canvas's shape rather than stretched to it, so the
-- geometry is not sheared, and the padding allows for the convergence of the meridians.
--
-- A row here is already a tile, not a test, so counting rows would draw Ookla's tiling rather
-- than its traffic: a village with one tile and a city with one tile would look alike. Summing
-- `tests` draws where people actually ran a speed test.
--
-- The brightness is normalised against the 99.5th percentile and raised to a fractional power.
-- One metropolitan tile holds more tests than most countries, and scaling against the maximum
-- leaves everything else black.
WITH 1200 AS w, 600 AS h,
     (SELECT (min(tile_y), max(tile_y), min(tile_x), max(tile_x)) FROM ookla_performance
      WHERE tile_y BETWEEN -90 AND 90 AND tile_x BETWEEN -180 AND 180) AS box,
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
         SELECT toUInt16(least(w - 1, greatest(0, floor((tile_x - lon0) / (lon1 - lon0) * w)))) AS x,
                toUInt16(least(h - 1, greatest(0, floor((lat1 - tile_y) / (lat1 - lat0) * h)))) AS y,
                sum(tests) AS c
         FROM ookla_performance
         WHERE tile_y BETWEEN -90 AND 90 AND tile_x BETWEEN -180 AND 180
         GROUP BY x, y
     ),
     -- Collected into one array so the table is read ONCE: a WITH subquery is inlined rather
     -- than materialised, so reading it for the cells and again for the percentile reads 301
     -- million rows twice.
     cells AS (SELECT groupArray((x, y, c)) AS a, quantile(0.995)(c) AS top FROM grid)
SELECT p.1 AS x, p.2 AS y,
       toUInt8(255 * least(1., v * 2.2)) AS r,
       toUInt8(255 * least(1., greatest(0., v * 2.2 - 0.55))) AS g,
       toUInt8(255 * least(1., greatest(0., v * 2.2 - 1.30))) AS b
FROM (SELECT arrayJoin(a) AS p, pow(least(1., p.3 / top), 0.45) AS v FROM cells)
SETTINGS output_format_image_width = 1200, output_format_image_height = 600
FORMAT PNG;
