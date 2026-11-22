-- Where people take photographs, as an image. Coastlines, roads and cities draw themselves.
--
-- Every photo is a point on a 2^32 x 2^32 Web Mercator square - that is what `mercator_x` and
-- `mercator_y` hold - and the table's sort key is the Morton curve over them, so a tile is a
-- primary key range. Zoom 0 is the whole world and the one view that cannot prune; raise the
-- zoom and pick a tile and it reads almost nothing.
--
-- Brightness is the log of the number of photos in a pixel, because a linear scale makes Paris
-- white and the rest of the world black.
--
--   clickhouse client --database datasets --query "$(cat 03_render_a_map_tile.sql)" > photos.png
WITH 1024 AS w, 1024 AS h,
     0 AS zoom, 0 AS tile_x, 0 AS tile_y,
     bitShiftLeft(1::UInt64, 32 - zoom) AS tile_size,
     tile_x * tile_size AS left, tile_y * tile_size AS top,
     intDiv(tile_size, w) AS px_size
SELECT least(255, toUInt8(30 * log2(1 + count())))::UInt8 AS r,
       least(255, toUInt8(36 * log2(1 + count())))::UInt8 AS g,
       least(255, toUInt8(24 * log2(1 + count())))::UInt8 AS b
FROM flickr_photos
WHERE mercator_x >= left AND mercator_x < left + tile_size
  AND mercator_y >= top  AND mercator_y < top + tile_size
GROUP BY intDiv(mercator_x - left, px_size) AS x,
         intDiv(mercator_y - top,  px_size) AS y
ORDER BY y * w + x WITH FILL FROM 0 TO w * h
FORMAT PNG;
