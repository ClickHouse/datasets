-- Draw the first 256 test digits of the optical handwriting set, as ClickHouse renders them.
--
--     clickhouse client --database datasets --queries-file 06_render_the_handwriting.sql --format PNG > digits.png
--
-- Each digit is an 8 x 8 grid of counts - how many of the 16 pixels in each 4 x 4 block of the
-- original 32 x 32 scan were black - so 0 to 16, row by row from the top left. FORMAT PNG draws on
-- a fixed 1024 x 1024 canvas from columns named x, y and v (grey), so a 16 x 16 sheet of 64 x 64
-- cells fills it exactly. Each digit is drawn seven times enlarged, 56 x 56, with a 4-pixel white
-- margin so the digits do not run into each other: every output pixel asks which block of which
-- digit it falls in, if any. Ink is dark, as on paper.
WITH 64 AS cell, 7 AS zoom, 4 AS margin,
     px - margin AS bx, py - margin AS by,
     bx >= 0 AND bx < 8 * zoom AND by >= 0 AND by < 8 * zoom AS inside
SELECT (n % 16) * cell + px AS x,
       intDiv(n, 16) * cell + py AS y,
       if(inside, toUInt8(255 - pixels[intDiv(by, zoom) * 8 + intDiv(bx, zoom) + 1] * 255 / 16), 255) AS v
FROM
(
    SELECT row - 1 AS n, pixels
    FROM uci_optical_handwriting
    WHERE file = 'optdigits.tes' AND row <= 256
)
ARRAY JOIN range(cell) AS px
ARRAY JOIN range(cell) AS py
FORMAT PNG;
