-- Every bird sighting on Earth, drawn as a map of the world. Nothing but the sightings is drawn: no
-- coastline, no borders, no roads.
--
--     clickhouse client --database datasets --queries-file 07_every_sighting.sql > world.png
--
-- `mercator_x` and `mercator_y` cover the whole square of the Web Mercator projection in 32 bits, so
-- a shift by 21 bits leaves a pixel of a map 2048 pixels wide. The canvas is the part of that map
-- between 77 degrees north and 53 degrees south. The colours are the ones of the density map on
-- https://adsb.exposed/?dataset=Birds: blue is full at 50 sightings in a pixel, green at 5,000 and red
-- at 500,000, so a few sightings are blue and the busiest places are white.
WITH 330 AS top                                  -- the row of the 2048 x 2048 map where the canvas starts
SELECT toUInt16(bitShiftRight(mercator_x, 21)) AS x,
       toUInt16(bitShiftRight(mercator_y, 21) - top) AS y,
       toUInt8(255 * pow(least(1, count() / 500000), 1/5)) AS r,
       toUInt8(255 * pow(least(1, count() / 5000), 1/5)) AS g,
       toUInt8(255 * pow(least(1, count() / 50), 1/5)) AS b
FROM birds
WHERE bitShiftRight(mercator_y, 21) >= top AND bitShiftRight(mercator_y, 21) < top + 1024
GROUP BY x, y
SETTINGS output_format_image_width = 2048, output_format_image_height = 1024
FORMAT PNG;
