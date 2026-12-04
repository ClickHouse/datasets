-- A contact sheet: the first sixteen training images of every class, one class to a row.
--
--     clickhouse client --database datasets --queries-file 05_contact_sheet.sql > sheet.png
--
-- 16 columns by 10 rows of 28 x 28 cells, scaled twice: 896 x 560. Each image's position on the
-- sheet comes from its rank within its class, and every pixel is placed from its byte offset.
-- Change the table to fashion_mnist or kmnist and nothing else needs to change; for emnist, add
-- WHERE split_name = 'balanced' and widen the grid to 47 rows.
WITH 2 AS zoom, 16 AS per_row
SELECT col * 28 * zoom + (i % 28) * zoom + dx AS x,
       label * 28 * zoom + intDiv(i, 28) * zoom + dy AS y,
       255 - v AS v
FROM (
    SELECT label, rank - 1 AS col, reinterpret(pixels, 'Array(UInt8)') AS p
    FROM (SELECT label, pixels, row_number() OVER (PARTITION BY label ORDER BY id) AS rank
          FROM mnist WHERE split = 'train')
    WHERE rank <= per_row
)
ARRAY JOIN p AS v, range(784) AS i
ARRAY JOIN range(zoom) AS dx
ARRAY JOIN range(zoom) AS dy
SETTINGS output_format_image_width = 896, output_format_image_height = 560
FORMAT PNG;
