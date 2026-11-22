-- The world as aircraft see it, drawn by the database and returned as a PNG.
--
-- This is the query behind adsb.exposed, reduced to one tile. Every position is a point on a
-- 2^32 x 2^32 Web Mercator square - that is what `mercator_x` and `mercator_y` are - and the
-- table's sort key is the Morton curve over them, so a tile is a primary key range: this one,
-- Central Europe at zoom 6, reads 30 million rows out of 1.6 billion and draws in a second and a
-- half. Set zoom/tile_x/tile_y to 0 for the whole world instead and it is four minutes, because
-- that is the one view with nothing to prune.
--
-- What you are looking at: red is cruising altitude, so the straight lines are airways; blue is
-- near the ground, so the dense knots are airports and the blue loops beside them are holding
-- patterns. The fans radiating from each hub are approach and departure paths.
--
-- Colour is altitude, the way the real map does it: blue near the ground, green in the middle,
-- red in the flight levels. Brightness is the log of how many reports fell in the pixel, because
-- a linear scale makes the approach paths into Heathrow white and the Atlantic black.
--
--   clickhouse client --database datasets --query "$(cat 03_map_tile.sql)" > planes.png
WITH 1024 AS w, 1024 AS h,
     6 AS zoom, 33 AS tile_x, 21 AS tile_y,   -- Central Europe; 0, 0, 0 is the whole world
     bitShiftLeft(1::UInt64, 32 - zoom) AS tile_size,
     tile_x * tile_size AS left, tile_y * tile_size AS top,
     intDiv(tile_size, w) AS px_size,
     least(1.0, greatest(0.0, avg(altitude) / 40000)) AS alt,
     least(255.0, 36 * log2(1 + count())) AS intensity
SELECT toUInt8(intensity * alt) AS r,
       toUInt8(intensity * (1 - abs(alt - 0.5) * 2)) AS g,
       toUInt8(intensity * (1 - alt)) AS b
FROM planes_sample100
WHERE mercator_x >= left AND mercator_x < left + tile_size
  AND mercator_y >= top  AND mercator_y < top + tile_size
GROUP BY intDiv(mercator_x - left, px_size) AS x,
         intDiv(mercator_y - top,  px_size) AS y
ORDER BY y * w + x WITH FILL FROM 0 TO w * h
FORMAT PNG;
