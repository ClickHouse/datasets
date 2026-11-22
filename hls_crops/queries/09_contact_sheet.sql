-- Sixty-four chips on one sheet, west to east across the country.
--
--     clickhouse client --database datasets --queries-file 09_contact_sheet.sql > sheet.png
--
-- Every 60th chip in longitude order, laid out eight across on a 1024 x 1024 canvas at 128
-- pixels a cell. Read it left to right, top to bottom and the country goes past: centre-pivot
-- irrigation circles on the high plains, then dryland wheat in squares a mile on a side, then
-- the braided Missouri and Mississippi, then the humid east.
--
-- The stretch is fixed here and adaptive in queries/06, and the difference is the point. Dividing
-- by each band's own mean flatters a single chip and destroys the comparison between chips: a
-- bare field and a forest both come out mid-grey, and the colour balance of every cell is
-- different. Dividing every chip by the same number - these are surface reflectance scaled by
-- 10,000, so 2,000 is about 20% reflectance - makes the sheet a map: dry ground is tan, crops
-- are green, and the gradient across the page is real.
--
-- Change `channel(3), channel(2), channel(1)` to `channel(4), channel(3), channel(2)` for false
-- colour, or add 12 to each band for the late-season observation instead of the early one.
SELECT modulo(idx - 1, 8) * 128 + modulo(i - 1, 128) AS x,
       intDiv(idx - 1, 8) * 128 + intDiv(i - 1, 128) AS y,
       rr AS r,
       gg AS g,
       bb AS b
FROM (
    SELECT idx, rs, gs, bs
    FROM (
        WITH 224 AS w, 18 AS nbands, 128 AS cell,
             reinterpret(substring(image, 1839), 'Array(Int16)') AS samples,
             (q, band) -> samples[(intDiv(intDiv(q, cell) * w, cell) * w
                                 + intDiv(modulo(q, cell) * w, cell)) * nbands + band] AS sample,
             (band) -> arrayMap(q -> toUInt8(greatest(0, least(255,
                 sample(q, band) * 255 / 2000))), range(cell * cell)) AS channel
        SELECT row_number() OVER (ORDER BY lon) AS idx,
               channel(3) AS rs, channel(2) AS gs, channel(1) AS bs
        FROM hls_crops
        WHERE chip_id IN (
            SELECT chip_id
            FROM (SELECT chip_id, row_number() OVER (ORDER BY lon) AS n FROM hls_crops)
            WHERE modulo(n, 60) = 1
            LIMIT 64)
    )
)
ARRAY JOIN rs AS rr, gs AS gg, bs AS bb, arrayEnumerate(rs) AS i
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
