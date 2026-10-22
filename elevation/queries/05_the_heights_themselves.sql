-- Reading individual heights out of a square.
--
-- `elevation` is 360,000 signed metres, row-major from the NORTH-WEST corner, so row 0 is the
-- northern edge and the height at (row, col) is
--
--     elevation[row * 600 + col + 1]
--
-- and that pixel's centre is at north - row/6000 degrees latitude, west + col/6000 longitude.
-- No decoding step: .hgt has no header, so the array is the file.
--
-- This takes the square containing the summit of Everest and walks a line through it.
WITH 600 AS n,
     arrayFilter(x -> x > -12000 AND x < 9000, elevation) AS real_m
SELECT
    tile, sub_row, sub_col,
    round(north, 4) AS north, round(west, 4) AS west,
    max_m AS summit_m,
    -- Where in the square the highest pixel is, and therefore where it is on Earth.
    indexOf(elevation, max_m) - 1 AS k,
    round(north - intDiv(k, n) / 6000.0, 5) AS summit_lat,
    round(west + modulo(k, n) / 6000.0, 5) AS summit_lon,
    -- A north-south transect down the middle of the square, every 60th pixel.
    arrayMap(r -> elevation[r * 60 * n + 300 + 1], range(10)) AS transect_m
FROM elevation_tiles
WHERE lat BETWEEN 27.9 AND 28.1 AND lon BETWEEN 86.8 AND 87.0
ORDER BY max_m DESC
LIMIT 1;
