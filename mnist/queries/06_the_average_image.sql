-- The average of every class, computed in SQL: ten blurred prototypes of 7,000 images each.
--
--     clickhouse client --database datasets --queries-file 06_the_average_image.sql > mean.png
--
-- sumForEach adds the 784-element arrays position by position, so one GROUP BY gives the mean
-- image of each class. These averages are themselves a classifier - assign a test image to the
-- nearest mean and MNIST comes out about 82% right - and they show why the hard cases are hard:
-- the mean 4 and the mean 9 differ by little more than the closing stroke at the top.
WITH 4 AS zoom
SELECT label * 28 * zoom + (i % 28) * zoom + dx AS x,
       intDiv(i, 28) * zoom + dy AS y,
       255 - toUInt8(m) AS v
FROM (
    SELECT label, arrayMap(s -> s / count(), sumForEach(arrayMap(x -> toUInt32(x), reinterpret(pixels, 'Array(UInt8)')))) AS mean
    FROM mnist
    GROUP BY label
)
ARRAY JOIN mean AS m, range(784) AS i
ARRAY JOIN range(zoom) AS dx
ARRAY JOIN range(zoom) AS dy
SETTINGS output_format_image_width = 1120, output_format_image_height = 112
FORMAT PNG;
