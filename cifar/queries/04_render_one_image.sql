-- Render one CIFAR-10 image as a PNG, straight out of the stored pixels.
--
--     clickhouse client --database datasets --queries-file 04_render_one_image.sql --format PNG > test-0.png
--
-- `pixels` is planar: 1,024 red bytes, then 1,024 green, then 1,024 blue, each plane row-major
-- over 32 x 32. So one reinterpret turns the row into an array and three slices of it are the
-- three channels - no per-pixel substring(), which would copy the string once per pixel.
--
-- The canvas is set to 256 x 256 and every source pixel drawn as an 8 x 8 block. The arrays are
-- built in the inner query, while the image is still one row, and only they are unnested: an
-- ARRAY JOIN with `pixels` in scope would copy it once per output pixel.
SELECT (i - 1) % 32 * 8 + dx AS x,
       intDiv(i - 1, 32) * 8 + dy AS y,
       r, g, b
FROM (
    SELECT arraySlice(p, 1, 1024) AS rs, arraySlice(p, 1025, 1024) AS gs, arraySlice(p, 2049, 1024) AS bs
    FROM (SELECT reinterpret(pixels, 'Array(UInt8)') AS p FROM cifar10 WHERE split = 'test' AND id = 0)
)
ARRAY JOIN rs AS r, gs AS g, bs AS b, arrayEnumerate(rs) AS i
ARRAY JOIN range(8) AS dx
ARRAY JOIN range(8) AS dy
SETTINGS output_format_image_width = 256, output_format_image_height = 256
FORMAT PNG;
