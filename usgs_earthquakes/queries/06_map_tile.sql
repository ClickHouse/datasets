-- A density tile over the Pacific ring of fire, using the materialized Mercator columns.
WITH bitShiftLeft(1::UInt64, 32 - 3) AS tile_size,
     tile_size * 1 AS x_begin, tile_size * 2 AS x_end,
     tile_size * 2 AS y_begin, tile_size * 3 AS y_end
SELECT
    bitShiftRight(mercator_x - x_begin, 32 - 8 - 3) AS x,
    bitShiftRight(mercator_y - y_begin, 32 - 8 - 3) AS y,
    count() AS events,
    round(max(mag), 1) AS strongest
FROM usgs_earthquakes
WHERE mercator_x >= x_begin AND mercator_x < x_end AND mercator_y >= y_begin AND mercator_y < y_end
GROUP BY x, y
ORDER BY events DESC
LIMIT 20;
