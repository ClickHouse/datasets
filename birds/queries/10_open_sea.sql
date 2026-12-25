-- The birds of the open sea. Albatrosses are yellow, petrels and shearwaters are magenta, storm petrels
-- are cyan, and penguins are green.
--
--     clickhouse client --database datasets --queries-file 10_open_sea.sql > sea.png
--
-- People see these birds from ships and from the shore, so the picture is the coasts and the routes of
-- the ships: the fan from Tierra del Fuego to Antarctica, the triangle with the Falkland Islands and
-- South Georgia, and the long lines across the oceans. A mixed colour is a mix of the birds: orange is
-- albatrosses with petrels. The canvas is the Mercator map from 67 degrees north to 73 degrees south.
WITH 500 AS top,
     pixels AS
     (
         SELECT bitShiftRight(mercator_x, 21) AS px, bitShiftRight(mercator_y, 21) AS py,
                least(1, 0.7 + 0.2 * log10(count())) AS light,
                avg(family = 'Diomedeidae') AS albatrosses,
                avg(family = 'Procellariidae') AS petrels,
                avg(family IN ('Hydrobatidae', 'Oceanitidae')) AS storm_petrels,
                avg(family = 'Spheniscidae') AS penguins
         FROM birds
         WHERE `order` IN ('Procellariiformes', 'Sphenisciformes')
           AND bitShiftRight(mercator_y, 21) >= top AND bitShiftRight(mercator_y, 21) < top + 1152
         GROUP BY px, py
     )
SELECT toUInt16(px) AS x, toUInt16(py - top) AS y,
       toUInt8(light * (255 * albatrosses + 240 * petrels +   0 * storm_petrels +  60 * penguins)) AS r,
       toUInt8(light * (210 * albatrosses +  70 * petrels + 220 * storm_petrels + 230 * penguins)) AS g,
       toUInt8(light * ( 40 * albatrosses + 190 * petrels + 255 * storm_petrels +  90 * penguins)) AS b
FROM pixels
SETTINGS output_format_image_width = 2048, output_format_image_height = 1152
FORMAT PNG;
