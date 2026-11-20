-- Where people take photographs, as an image. Coastlines, roads and cities draw themselves.
--
-- Same arrangement as the planes and ships maps: the sort key is a Morton curve over Web
-- Mercator, so the WHERE is a primary key range. Brightness is the log of the count per pixel,
-- because a linear scale makes Paris white and the rest of the world black.
--
--   clickhouse client --query "$(cat 03_render_a_map_tile.sql)" > photos.png
WITH 1024 AS w, 1024 AS h,
     0 AS zoom, 0 AS tile_x, 0 AS tile_y,
     bitShiftRight(65536, zoom) AS crop,
     tile_x * crop AS left, tile_y * crop AS top
SELECT least(255, toUInt8(30 * log2(1 + count())))::UInt8 AS r,
       least(255, toUInt8(36 * log2(1 + count())))::UInt8 AS g,
       least(255, toUInt8(24 * log2(1 + count())))::UInt8 AS b
FROM flickr_photos
WHERE mercator_x >= left AND mercator_x < left + crop
  AND mercator_y >= top  AND mercator_y < top + crop
GROUP BY (mercator_x - left) DIV (crop DIV w) AS x,
         (mercator_y - top)  DIV (crop DIV h) AS y
ORDER BY y * w + x WITH FILL FROM 0 TO w * h
FORMAT PNG;
