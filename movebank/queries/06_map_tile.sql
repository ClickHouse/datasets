-- A density tile over Europe, using the materialized Mercator columns.
WITH bitShiftLeft(1::UInt64, 32 - 4) AS tile_size,
     tile_size * 8 AS x_begin, tile_size * 9 AS x_end,
     tile_size * 5 AS y_begin, tile_size * 6 AS y_end
SELECT
    bitShiftRight(mercator_x - x_begin, 32 - 9 - 4) AS x,
    bitShiftRight(mercator_y - y_begin, 32 - 9 - 4) AS y,
    count() AS fixes,
    topK(1)(taxon)[1] AS commonest_species
FROM movebank_events
WHERE mercator_x >= x_begin AND mercator_x < x_end AND mercator_y >= y_begin AND mercator_y < y_end
GROUP BY x, y
ORDER BY fixes DESC
LIMIT 1000;
