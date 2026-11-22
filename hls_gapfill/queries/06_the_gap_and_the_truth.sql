-- One validation chip as the task sees it: three dates across, truth on top, gap below.
--
--     clickhouse client --database datasets --queries-file 06_the_gap_and_the_truth.sql > gap.png
--
-- Six panels on a 1344 x 896 canvas. The top row is `image`, the three dates the satellite
-- actually saw; the bottom is `masked_image`, the same three with a real cloud shape zeroed
-- out of one or more of them. Reconstructing the black is the whole problem.
--
-- The pixels are reachable by arithmetic: 1,838 bytes of TIFF header and then 903,168
-- little-endian Int16, pixel-interleaved, so band b of pixel (x, y) is at 1-based index
-- (y * 224 + x) * 18 + b. reinterpret() converts the whole range in one step - do not reach for
-- substring() per pixel, which replicates the 1.8 MB blob once per array element.
--
-- Both channels of the comparison are built as arrays while the row is still one row; only the
-- arrays reach the ARRAY JOIN. The blob is never unnested.
--
-- A fixed stretch, not one anchored on the chip's own mean: the two rows have to be comparable
-- to each other, and a mean computed over an image with a hole in it is not the same number as
-- one computed over the image whole. These are surface reflectance scaled by 10,000, so 2,000
-- is about 20% reflectance.
SELECT modulo(i - 1, 1344) AS x,
       intDiv(i - 1, 1344) AS y,
       rr AS r,
       gg AS g,
       bb AS b
FROM (
    SELECT rs, gs, bs
    FROM (
        WITH 224 AS w, 18 AS nbands, 2 AS zoom, 448 AS panel, 1344 AS cw, 896 AS ch,
             reinterpret(substring(image, 1839), 'Array(Int16)') AS truth,
             reinterpret(substring(masked_image, 1839), 'Array(Int16)') AS gap,
             -- q is a canvas pixel: which panel is it in, and which source pixel inside it?
             (q) -> intDiv(modulo(q, cw), panel) AS date_of,          -- 0, 1 or 2
             (q) -> intDiv(intDiv(q, cw), panel) AS row_of,           -- 0 truth, 1 gap
             (q) -> (intDiv(modulo(intDiv(q, cw), panel), zoom) * w
                   + intDiv(modulo(modulo(q, cw), panel), zoom)) * nbands AS pixel_of,
             (band) -> arrayMap(q -> toUInt8(greatest(0, least(255,
                 if(row_of(q) = 0, truth[pixel_of(q) + date_of(q) * 6 + band],
                                     gap[pixel_of(q) + date_of(q) * 6 + band]) * 255 / 2000))),
                 range(cw * ch)) AS channel
        SELECT channel(3) AS rs, channel(2) AS gs, channel(1) AS bs
        FROM hls_gapfill_chips
        WHERE chip_id = 'chip_027_083'
    )
)
ARRAY JOIN rs AS rr, gs AS gg, bs AS bb, arrayEnumerate(rs) AS i
SETTINGS output_format_image_width = 1344, output_format_image_height = 896
FORMAT PNG;
