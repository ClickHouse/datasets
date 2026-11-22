-- The growing season as a three-frame animation, from one row.
--
--     clickhouse client --database datasets --queries-file 08_the_season_as_an_animation.sql > season.png
--
-- The eighteen bands are six bands seen three times, so the three dates are already in the row
-- and an animation is just a `t` column. FORMAT PNG writes an APNG when `t` is present; one unit
-- of t is 1/60 of a second by default, so 0, 45 and 90 gives three quarters of a second a frame.
--
-- Bare soil turns green and then back; a forest in the corner stays put all season. THIS DATASET
-- Does not publish the three dates - the source says only that each was the clearest scene
-- available early, mid and late between March and September 2022 - so the interval is not
-- uniform and differs from chip to chip, and the animation shows an order rather than a rate.
-- For this chip the dates are in hls_gapfill, which covers 3,845 of the 3,854:
--
--     SELECT image_dates FROM hls_gapfill_chips WHERE chip_id = 'chip_003_062'
--
-- The nesting is what keeps it affordable: the three frames' channels are built as arrays while
-- `image` is still a single row, the outer ARRAY JOIN unnests frames, and the one after it
-- unnests pixels. The 1.8 MB blob is never replicated.
SELECT modulo(i - 1, 896) AS x,
       intDiv(i - 1, 896) AS y,
       rr AS r,
       gg AS g,
       bb AS b,
       t
FROM (
    SELECT f AS t, fr AS rs, fg AS gs, fb AS bs
    FROM (
        SELECT frames_r, frames_g, frames_b
        FROM (
            WITH 224 AS w, 18 AS nbands, 4 AS zoom, 896 AS canvas,
                 reinterpret(substring(image, 1839), 'Array(Int16)') AS samples,
                 (q, band) -> samples[(intDiv(intDiv(q, canvas), zoom) * w
                                     + intDiv(modulo(q, canvas), zoom)) * nbands + band] AS sample,
                 (band) -> arrayMap(q -> toUInt8(greatest(0, least(255,
                     sample(q, band) * 255 / (2.5 * band_mean[band])))), range(canvas * canvas)) AS channel
            SELECT arrayMap(d -> channel(3 + (d - 1) * 6), [1, 2, 3]) AS frames_r,
                   arrayMap(d -> channel(2 + (d - 1) * 6), [1, 2, 3]) AS frames_g,
                   arrayMap(d -> channel(1 + (d - 1) * 6), [1, 2, 3]) AS frames_b
            FROM hls_crops
            WHERE chip_id = 'chip_003_062'
        )
    )
    ARRAY JOIN frames_r AS fr, frames_g AS fg, frames_b AS fb, [0, 45, 90] AS f
)
ARRAY JOIN rs AS rr, gs AS gg, bs AS bb, arrayEnumerate(rs) AS i
SETTINGS output_format_image_width = 896, output_format_image_height = 896
FORMAT PNG;
