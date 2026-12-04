-- CIFAR-100 as a contact sheet: all hundred classes, nine test images each.
--
--     clickhouse client --database datasets --queries-file 06_cifar100_contact_sheet.sql --format PNG > sheet100.png
--
-- A 10 x 10 grid of classes in label order - apple top left, worm bottom right - each class a
-- 3 x 3 block of 32-pixel images, so a block is 96 pixels and the sheet 960 x 960. The labels
-- are alphabetical, so neighbouring blocks are unrelated; order by coarse_label instead to
-- see the superclasses side by side.
SELECT label % 10 * 96 + k % 3 * 32 + (i - 1) % 32 AS x,
       intDiv(label, 10) * 96 + intDiv(k, 3) * 32 + intDiv(i - 1, 32) AS y,
       r, g, b
FROM (
    SELECT label, k,
           arraySlice(p, 1, 1024) AS rs, arraySlice(p, 1025, 1024) AS gs, arraySlice(p, 2049, 1024) AS bs
    FROM (
        SELECT label, reinterpret(pixels, 'Array(UInt8)') AS p,
               row_number() OVER (PARTITION BY label ORDER BY id) - 1 AS k
        FROM cifar100 WHERE split = 'test'
    )
    WHERE k < 9
)
ARRAY JOIN rs AS r, gs AS g, bs AS b, arrayEnumerate(rs) AS i
SETTINGS output_format_image_width = 960, output_format_image_height = 960
FORMAT PNG;
