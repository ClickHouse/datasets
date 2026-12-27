-- A year of migration, one frame per week, as an animated PNG. The Barn Swallow is orange, the
-- Ruby-throated Hummingbird is green, and the Sandhill Crane is blue. The bar at the bottom is the year.
--
--     clickhouse client --database datasets --queries-file 11_migration.sql > migration.png
--
-- All the years are put together. The brightness is the share of the species among all the sightings of
-- the week in a cell of 4 x 4 pixels, and not the number: people report far more birds in May than in
-- December, and a count would show the people. Twenty sightings are added to the total, so that a cell with
-- a single report stays dark. A cell with none of the three birds is dark grey. Where birds share a cell,
-- their colours add up: swallows with hummingbirds are yellow. A row with a column `t` belongs to the
-- frame that starts at that time, in units of 1/60 of a second.
WITH 640 AS side, 4 AS cell,
     -130 AS west, 62 AS north, 100 AS degrees,
     toUInt32(0xFFFFFFFF * (west + 180) / 360) AS x0,
     toUInt32(0xFFFFFFFF * (1/2 - log(tan((north + 90) / 360 * pi())) / 2 / pi())) AS y0,
     toUInt32(0xFFFFFFFF * degrees / 360) AS extent,
     cells AS
     (
         SELECT intDiv((mercator_x - x0) * intDiv(side, cell), extent) AS cx,
                intDiv((mercator_y - y0) * intDiv(side, cell), extent) AS cy,
                least(51, intDiv(toDayOfYear(date) - 1, 7)) AS week,
                count() AS c,
                countIf(species = 'Hirundo rustica') AS swallow,
                countIf(species = 'Archilochus colubris') AS hummingbird,
                countIf(species = 'Antigone canadensis') AS crane
         FROM birds
         WHERE mercator_x >= x0 AND mercator_x < x0 + extent
           AND mercator_y >= y0 AND mercator_y < y0 + extent
           AND date > '1970-01-01'
         GROUP BY cx, cy, week
         HAVING cy < 159
     )
SELECT toUInt16(cx * cell + dx) AS x, toUInt16(cy * cell + dy) AS y,
       toUInt32(week * 12) AS t,
       toUInt8(least(255, 28 + 255 * s)) AS r,
       toUInt8(least(255, 28 + 130 * s + 230 * h + 90 * k)) AS g,
       toUInt8(least(255, 34 + 20 * s + 60 * h + 255 * k)) AS b
FROM
(
    SELECT cx, cy, week,
           least(1, sqrt(swallow / (c + 20) * 25)) AS s,
           least(1, sqrt(hummingbird / (c + 20) * 25)) AS h,
           least(1, sqrt(crane / (c + 20) * 40)) AS k
    FROM cells
)
ARRAY JOIN range(cell) AS dx
ARRAY JOIN range(cell) AS dy
UNION ALL
SELECT toUInt16(bar) AS x, toUInt16(636 + dy) AS y, toUInt32(week * 12) AS t,
       200::UInt8 AS r, 200::UInt8 AS g, 200::UInt8 AS b
FROM (SELECT number AS week FROM numbers(52))
ARRAY JOIN range(intDiv((week + 1) * 640, 52)) AS bar
ARRAY JOIN range(cell) AS dy
SETTINGS output_format_image_width = 640, output_format_image_height = 640
FORMAT PNG;
