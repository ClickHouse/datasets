-- The world's shipping lanes as an image, straight out of the database.
--
-- Same arrangement as the planes map: every position is a point on a 65536x65536 Web Mercator
-- square via the Morton curve, which is also the table's sort key, so the WHERE below is a
-- primary key range and not a scan. Brightness is the log of the number of reports in a pixel -
-- linear makes the Channel white and everything else black.
--
-- Pipe it to a file to look at it:
--   clickhouse client --query "$(cat 06_render_a_map_tile.sql)" > ships.png
WITH 1024 AS w, 1024 AS h,
     0 AS zoom, 0 AS tile_x, 0 AS tile_y,
     bitShiftRight(65536, zoom) AS crop,
     tile_x * crop AS left, tile_y * crop AS top
SELECT least(255, toUInt8(32 * log2(1 + count())))::UInt8 AS r,
       least(255, toUInt8(28 * log2(1 + count())))::UInt8 AS g,
       least(255, toUInt8(40 * log2(1 + count())))::UInt8 AS b
FROM ais_positions
WHERE mercator_x >= left AND mercator_x < left + crop
  AND mercator_y >= top  AND mercator_y < top + crop
GROUP BY (mercator_x - left) DIV (crop DIV w) AS x,
         (mercator_y - top)  DIV (crop DIV h) AS y
ORDER BY y * w + x WITH FILL FROM 0 TO w * h
FORMAT PNG;
