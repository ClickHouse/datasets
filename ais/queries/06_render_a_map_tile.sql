-- The world's shipping lanes as an image, straight out of the database.
--
-- Same arrangement as the planes map: every position is a point on a 2^32 x 2^32 Web Mercator
-- square - `mercator_x` and `mercator_y` - and the table's sort key is the Morton curve over
-- them, so a tile is a primary key range. Zoom 0 is the whole world and the one view with
-- nothing to prune; raise the zoom and pick a tile to read almost nothing.
--
-- Brightness is the log of the number of reports in a pixel. Linear makes the Channel and the
-- Malacca Strait white and everything else black.
--
--   clickhouse client --database datasets --query "$(cat 06_render_a_map_tile.sql)" > ships.png
WITH 1024 AS w, 1024 AS h,
     0 AS zoom, 0 AS tile_x, 0 AS tile_y,
     bitShiftLeft(1::UInt64, 32 - zoom) AS tile_size,
     tile_x * tile_size AS left, tile_y * tile_size AS top,
     intDiv(tile_size, w) AS px_size
SELECT least(255, toUInt8(32 * log2(1 + count())))::UInt8 AS r,
       least(255, toUInt8(28 * log2(1 + count())))::UInt8 AS g,
       least(255, toUInt8(40 * log2(1 + count())))::UInt8 AS b
FROM ais_positions
WHERE mercator_x >= left AND mercator_x < left + tile_size
  AND mercator_y >= top  AND mercator_y < top + tile_size
GROUP BY intDiv(mercator_x - left, px_size) AS x,
         intDiv(mercator_y - top,  px_size) AS y
ORDER BY y * w + x WITH FILL FROM 0 TO w * h
FORMAT PNG;
