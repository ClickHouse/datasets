-- Render a chip as a PNG, straight out of the stored GeoTIFF.
--
--     clickhouse client --database datasets --queries-file 06_render_one_chip.sql > chip.png
--
-- The pixels are reachable by arithmetic because the file is uncompressed: 1,838 bytes of TIFF
-- header and then 903,168 little-endian Int16 samples, pixel-interleaved. reinterpret() converts
-- the whole range to an array once; band b of pixel (x, y) is then at index
--
--     (y * 224 + x) * 18 + b
--
-- NOT substring() PER PIXEL. The obvious spelling replicates the 1.8 MB blob once per array
-- element and asks the server for 1.49 TiB. See queries/05.
--
-- The canvas is set, not assumed. FORMAT PNG draws 1024 x 1024 by default and takes columns
-- named x, y and r, g, b (or v for greyscale, a for alpha, t for an animation frame). Setting
-- output_format_image_width/height to 896 makes it exactly four screen pixels per 30 m ground
-- pixel, so nothing is cropped and nothing is left black.
--
-- The blob is never array joined. The three channels are built as arrays while `image` is still
-- one row, and only those arrays are unnested - the inner subquery exists to stop the blob
-- reaching the ARRAY JOIN, where it would be copied 802,816 times.
--
-- True colour is bands 3, 2, 1 - red, green, blue of the first observation. Add 6 for the second
-- observation and 12 for the third. For the false-colour infrared image every remote sensing
-- course starts with, use bands 4, 3, 2: vegetation glows, because leaves reflect near infrared
-- hard and visible red hardly at all.
--
-- The stretch is anchored on each band's own mean, mapping 0 to black and two and a half times
-- the mean to white. band_min/band_max would be the obvious choice and gives a far darker
-- picture: a single bright roof sets band_max for the whole chip. For colour that is comparable
-- between chips rather than flattering to each, use a fixed divisor instead - these are surface
-- reflectance scaled by 10,000, so least(255, v * 255 / 1500) is a reasonable fixed stretch.
SELECT modulo(i - 1, 896) AS x,
       intDiv(i - 1, 896) AS y,
       rr AS r,
       gg AS g,
       bb AS b
FROM (
    SELECT rs, gs, bs
    FROM (
        WITH 224 AS w, 18 AS nbands, 4 AS zoom, 896 AS canvas,
             reinterpret(substring(image, 1839), 'Array(Int16)') AS samples,
             (q, band) -> samples[(intDiv(intDiv(q, canvas), zoom) * w
                                 + intDiv(modulo(q, canvas), zoom)) * nbands + band] AS sample,
             (band) -> arrayMap(q -> toUInt8(greatest(0, least(255,
                 sample(q, band) * 255 / (2.5 * band_mean[band])))), range(canvas * canvas)) AS channel
        SELECT channel(3) AS rs, channel(2) AS gs, channel(1) AS bs
        FROM hls_crops
        WHERE chip_id = 'chip_003_062'
    )
)
ARRAY JOIN rs AS rr, gs AS gg, bs AS bb, arrayEnumerate(rs) AS i
SETTINGS output_format_image_width = 896, output_format_image_height = 896
FORMAT PNG;
