-- A 1024x1024 density tile (zoom 6, x=33, y=21: Central Europe) from the Mercator columns and the Morton-ordered key.
WITH 6 AS z, 33 AS tx, 21 AS ty, bitShiftLeft(1::UInt64, 32 - z) AS tile_size
SELECT intDiv(mercator_x - tx * tile_size, intDiv(tile_size, 1024)) AS px, intDiv(mercator_y - ty * tile_size, intDiv(tile_size, 1024)) AS py, count() AS c
FROM planes_sample10
WHERE mercator_x >= tx * tile_size AND mercator_x < (tx + 1) * tile_size AND mercator_y >= ty * tile_size AND mercator_y < (ty + 1) * tile_size
GROUP BY px, py ORDER BY c DESC LIMIT 10;
