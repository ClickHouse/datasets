-- /usr/bin/ls with every overlapping trigram painted as its own colour: one pixel per byte offset.
--     clickhouse client --database datasets --queries-file 10_trigrams_as_colours.sql > ls-trigrams.png
--
-- No palette, no classes: the pixel at offset i is the colour (red, green, blue) = (byte i,
-- byte i+1, byte i+2), straight from the file. The trigrams overlap the way `ngrams(s, 3)` does -
-- one per position, each sharing two bytes with the next - so the image is 179,078 pixels for
-- 179,080 bytes, and a repeated pattern of period p shows as a stripe of period p.
--
-- What it shows that a class map hides is the values. Zero runs are black and 0xFF runs white;
-- ASCII text is a calm mid grey, because all three channels sit between 0x20 and 0x7E; code is
-- saturated noise, every channel anywhere in 0-255, with recurring instruction sequences as
-- recurring colours. The tables at the end are fixed-width records of small integers, so they
-- are dark and banded at the record width.
--
-- `ngrams` itself works on UTF-8 code points, not bytes, so the byte-exact form is three slices
-- of the byte array, offset by 0, 1 and 2 and all n - 2 long, zipped by one ARRAY JOIN.
SELECT
    (i - 1) % 512 AS x,
    intDiv(i - 1, 512) AS y,
    c0 AS r,
    c1 AS g,
    c2 AS b
FROM
(
    SELECT arraySlice(bytes, 1, length(bytes) - 2) AS t0,
           arraySlice(bytes, 2, length(bytes) - 2) AS t1,
           arraySlice(bytes, 3, length(bytes) - 2) AS t2
    FROM
    (
        SELECT reinterpret(content, 'Array(UInt8)') AS bytes
        FROM debian_binary_files
        WHERE package = 'coreutils' AND member = 'data' AND path = '/usr/bin/ls'
        LIMIT 1
    )
)
ARRAY JOIN t0 AS c0, t1 AS c1, t2 AS c2, arrayEnumerate(t0) AS i
SETTINGS output_format_image_width = 512, output_format_image_height = 350
FORMAT PNG;
