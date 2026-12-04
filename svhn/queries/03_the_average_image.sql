-- The average image of each digit, 0 to 9 left to right, drawn as a PNG.
--
--     clickhouse client --database datasets --queries-file 03_the_average_image.sql --format PNG > average.png
--
-- avgForEach averages the pixel arrays position by position, so each class collapses to one
-- 32 x 32 image of what its training crops have in common. The shape of every digit survives
-- the averaging, which says how consistently the crops are centred - and so do the shadows of
-- the neighbouring digits at the left and right edges, which is what makes SVHN harder than
-- MNIST: the crop is a box around one digit of a longer number.
--
-- Greyscale - the mean of the three channels - and stretched per class from its darkest to its
-- lightest pixel, because the averages sit in a narrow band around mid-grey. Each image is
-- drawn 3x, ten across, on a 960 x 96 canvas.
SELECT label * 96 + (i - 1) % 32 * 3 + dx AS x,
       intDiv(i - 1, 32) * 3 + dy AS y,
       toUInt8(255 * (m - lo) / (hi - lo)) AS v
FROM (
    SELECT label, grey, arrayMin(grey) AS lo, arrayMax(grey) AS hi
    FROM (
        SELECT label,
               arrayMap(k -> (mean[k] + mean[k + 1024] + mean[k + 2048]) / 3, range(1, 1025)) AS grey
        FROM (
            SELECT label, avgForEach(reinterpret(pixels, 'Array(UInt8)')) AS mean
            FROM svhn WHERE split = 'train' GROUP BY label
        )
    )
)
ARRAY JOIN grey AS m, arrayEnumerate(grey) AS i
ARRAY JOIN range(3) AS dx
ARRAY JOIN range(3) AS dy
SETTINGS output_format_image_width = 960, output_format_image_height = 96
FORMAT PNG;
