-- One row from each table, on one sheet: digits, clothes, cursive kana, letters and kanji.
--
--     clickhouse client --database datasets --queries-file 08_eight_datasets_one_sheet.sql > family.png
--
-- Every table here shares one layout - row-major bytes, 0 for the background - so a single
-- drawing query serves them all once they are lined up with UNION ALL. Kanji are 64 x 64 and
-- are drawn at their own size in a taller row; the 28 x 28 tables are scaled twice.
WITH 16 AS per_row, 64 AS cell
SELECT col * cell + (i % side) * zoom + dx AS x,
       row * cell + intDiv(i, side) * zoom + dy AS y,
       255 - v AS v
FROM (
    SELECT row, col, side, intDiv(cell, side) AS zoom, reinterpret(pixels, 'Array(UInt8)') AS p
    FROM (
        SELECT 0 AS row, toUInt32(id) % per_row AS col, 28 AS side, pixels FROM mnist WHERE split = 'test' AND id < per_row
        UNION ALL SELECT 1, id % per_row, 28, pixels FROM fashion_mnist WHERE split = 'test' AND id < per_row
        UNION ALL SELECT 2, id % per_row, 28, pixels FROM kmnist WHERE split = 'test' AND id < per_row
        UNION ALL SELECT 3, id % per_row, 28, pixels FROM kuzushiji49 WHERE split = 'test' AND id < per_row
        UNION ALL SELECT 4, id % per_row, 28, pixels FROM emnist WHERE split_name = 'letters' AND split = 'test' AND id < per_row
        UNION ALL SELECT 5, id % per_row, 28, pixels FROM emnist WHERE split_name = 'byclass' AND split = 'test' AND id < per_row
        UNION ALL SELECT 6, id % per_row, 28, pixels FROM xnist WHERE id < per_row
        UNION ALL SELECT 7, toUInt32(rank - 1), 64, pixels
                  FROM (SELECT pixels, row_number() OVER (ORDER BY cityHash64(file)) AS rank FROM kuzushiji_kanji)
                  WHERE rank <= per_row
    )
)
ARRAY JOIN p AS v, range(side * side) AS i
ARRAY JOIN range(zoom) AS dx
ARRAY JOIN range(zoom) AS dy
SETTINGS output_format_image_width = 1024, output_format_image_height = 512
FORMAT PNG;
