-- Who drew Europe: every mapper has a colour of their own. A pixel has the average colour of its nodes, so a region
-- drawn by one person or one import has a clear colour, and a place where many people worked is grey.
--
--     clickhouse client --database datasets --queries-file 17_mappers.sql > mappers.png
--
-- The colour is a hash of the user id. The canvas is a square of the Mercator map. The table is ordered by the Morton
-- curve of the two Mercator columns, so the two ranges skip most of the rest of the world.
WITH 1024 AS side,
     -12 AS west, 61 AS north, 40 AS degrees,
     toUInt32(0xFFFFFFFF * (west + 180) / 360) AS x0,
     toUInt32(0xFFFFFFFF * (1/2 - log(tan((north + 90) / 360 * pi())) / 2 / pi())) AS y0,
     toUInt32(0xFFFFFFFF * degrees / 360) AS extent,
     cityHash64(uid) AS hash,
     0.35 + 0.65 * pow(least(1, count() / 20000), 1/3) AS light
SELECT toUInt16(intDiv((mercator_x - x0) * side, extent)) AS x,
       toUInt16(intDiv((mercator_y - y0) * side, extent)) AS y,
       toUInt8(light * avg(hash % 256)) AS r,
       toUInt8(light * avg(intDiv(hash, 256) % 256)) AS g,
       toUInt8(light * avg(255 - (hash % 256 + intDiv(hash, 256) % 256) / 2)) AS b
FROM osm_nodes
WHERE mercator_x >= x0 AND mercator_x < x0 + extent
  AND mercator_y >= y0 AND mercator_y < y0 + extent
GROUP BY x, y
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
