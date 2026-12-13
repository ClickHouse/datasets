-- Density tile at zoom 8 covering the Netherlands, computed from the Mercator columns (the Morton key prunes the scan).
WITH 8 AS z, 131 AS tx, 84 AS ty, bitShiftLeft(1::UInt64, 32 - z) AS tile_size
SELECT intDiv(mercator_x - tx * tile_size, intDiv(tile_size, 256)) AS px, intDiv(mercator_y - ty * tile_size, intDiv(tile_size, 256)) AS py, count() AS nodes
FROM osm_nodes_sample100
WHERE mercator_x >= tx * tile_size AND mercator_x < (tx + 1) * tile_size AND mercator_y >= ty * tile_size AND mercator_y < (ty + 1) * tile_size
GROUP BY px, py ORDER BY nodes DESC LIMIT 1000;
