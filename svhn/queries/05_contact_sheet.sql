-- The first 1,024 test images as a contact sheet.
--
--     clickhouse client --database datasets --queries-file 05_contact_sheet.sql --format PNG > sheet.png
--
-- A 32 x 32 grid of 32 x 32 crops fills FORMAT PNG's default 1024 x 1024 canvas exactly, with no
-- scaling and nothing left over. Each crop's three channels come from one reinterpret and three
-- slices of the planar pixels, built while the image is still one row; only the arrays are
-- unnested, never `pixels` itself.
SELECT cell % 32 * 32 + (i - 1) % 32 AS x,
       intDiv(cell, 32) * 32 + intDiv(i - 1, 32) AS y,
       r, g, b
FROM (
    SELECT id AS cell,
           arraySlice(p, 1, 1024) AS rs, arraySlice(p, 1025, 1024) AS gs, arraySlice(p, 2049, 1024) AS bs
    FROM (SELECT id, reinterpret(pixels, 'Array(UInt8)') AS p FROM svhn WHERE split = 'test' AND id < 1024)
)
ARRAY JOIN rs AS r, gs AS g, bs AS b, arrayEnumerate(rs) AS i
FORMAT PNG;
