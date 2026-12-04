-- Draw an image straight from the table with FORMAT PNG.
--
--     clickhouse client --database datasets --queries-file 04_render_one_image.sql > test-0.png
--
-- MNIST test image 0, which is a 7, scaled sixteen times onto a 448 x 448 canvas. FORMAT PNG
-- takes columns x, y and v (greyscale; r, g, b for colour), and the canvas is sized to fit with
-- output_format_image_width and _height. The pixels are row-major, so output pixel (px, py)
-- reads source byte intDiv(py, 16) * 28 + intDiv(px, 16), plus one because arrays count from 1.
-- 255 - ... draws dark ink on white paper; drop it for the white-on-black of the raw values.
--
-- The image is decoded once, in the inner query, and only the 784-element array goes on to the
-- ARRAY JOIN: the blob is never copied per pixel.
SELECT px AS x, py AS y, 255 - p[intDiv(py, 16) * 28 + intDiv(px, 16) + 1] AS v
FROM (SELECT reinterpret(pixels, 'Array(UInt8)') AS p FROM mnist WHERE split = 'test' AND id = 0)
ARRAY JOIN range(448) AS px
ARRAY JOIN range(448) AS py
SETTINGS output_format_image_width = 448, output_format_image_height = 448
FORMAT PNG;
