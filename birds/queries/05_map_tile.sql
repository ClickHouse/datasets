-- A density tile, the way adsb.exposed draws the map: Mercator coordinates are materialized columns
-- and the table is ordered by their Morton code, so a tile is a short range scan.
WITH bitShiftLeft(1::UInt64, 32 - 6) AS tile_size,
     tile_size * 20 AS x_begin, tile_size * 21 AS x_end,
     tile_size * 21 AS y_begin, tile_size * 22 AS y_end
SELECT
    bitShiftRight(mercator_x - x_begin, 32 - 10 - 6) AS x,
    bitShiftRight(mercator_y - y_begin, 32 - 10 - 6) AS y,
    count() AS observations
FROM birds_sample10
WHERE mercator_x >= x_begin AND mercator_x < x_end AND mercator_y >= y_begin AND mercator_y < y_end
GROUP BY x, y
ORDER BY observations DESC
LIMIT 1000;
