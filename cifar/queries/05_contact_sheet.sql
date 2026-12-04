-- CIFAR-10 as a contact sheet: 96 test images of each class, one class per three rows.
--
--     clickhouse client --database datasets --queries-file 05_contact_sheet.sql --format PNG > sheet.png
--
-- 32 images of 32 pixels fill a 1,024-pixel row exactly, and 96 images per class is three such
-- rows, so the ten classes take 30 rows - a 1024 x 960 canvas - in label order: airplane,
-- automobile, bird, cat, deer, dog, frog, horse, ship, truck from the top.
--
-- Each image's channels are three slices of one reinterpret, built while it is still one row;
-- only the arrays are unnested, never `pixels` itself.
SELECT cell % 32 * 32 + (i - 1) % 32 AS x,
       intDiv(cell, 32) * 32 + intDiv(i - 1, 32) AS y,
       r, g, b
FROM (
    SELECT label * 96 + k AS cell,
           arraySlice(p, 1, 1024) AS rs, arraySlice(p, 1025, 1024) AS gs, arraySlice(p, 2049, 1024) AS bs
    FROM (
        SELECT label, reinterpret(pixels, 'Array(UInt8)') AS p,
               row_number() OVER (PARTITION BY label ORDER BY id) - 1 AS k
        FROM cifar10 WHERE split = 'test'
    )
    WHERE k < 96
)
ARRAY JOIN rs AS r, gs AS g, bs AS b, arrayEnumerate(rs) AS i
SETTINGS output_format_image_width = 1024, output_format_image_height = 960
FORMAT PNG;
