-- The border between two crows. The Carrion Crow is blue, the Hooded Crow is orange, and the places
-- with both are white. Sightings of all other birds are dark grey, and they show where people looked.
--
--     clickhouse client --database datasets --queries-file 09_two_crows.sql > crows.png
--
-- The two birds are close relatives. They meet along a narrow line through Scotland, Denmark, Germany,
-- Czechia, Austria and the Alps, and they have mixed offspring there. The canvas is a square of the
-- Mercator map. The table is ordered by the Morton curve of the two Mercator columns, so the two ranges
-- read only the part of the table around that square.
WITH 1024 AS side,
     -12 AS west, 66 AS north, 48 AS degrees,
     toUInt32(0xFFFFFFFF * (west + 180) / 360) AS x0,
     toUInt32(0xFFFFFFFF * (1/2 - log(tan((north + 90) / 360 * pi())) / 2 / pi())) AS y0,
     toUInt32(0xFFFFFFFF * degrees / 360) AS extent
SELECT toUInt16(intDiv((mercator_x - x0) * side, extent)) AS x,
       toUInt16(intDiv((mercator_y - y0) * side, extent)) AS y,
       toUInt8(255 * least(1, 0.12 + 0.6 * log10(1 + countIf(species = 'Corvus cornix')))) AS r,
       toUInt8(255 * least(1, 0.12 + 0.34 * log10(1 + countIf(species = 'Corvus corone')) + 0.24 * log10(1 + countIf(species = 'Corvus cornix')))) AS g,
       toUInt8(255 * least(1, 0.12 + 0.6 * log10(1 + countIf(species = 'Corvus corone')))) AS b
FROM birds
WHERE mercator_x >= x0 AND mercator_x < x0 + extent
  AND mercator_y >= y0 AND mercator_y < y0 + extent
GROUP BY x, y
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
