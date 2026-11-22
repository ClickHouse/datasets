-- Make a training example: take a clear chip, take a real cloud, and put one over the other.
--
--     clickhouse client --database datasets --queries-file 07_make_a_training_example.sql > example.png
--
-- This is the recipe the dataset is built around. Only the 1,620 validation chips come
-- pre-masked, so that everyone is scored against the same holes; for training you pair any of
-- the 6,231 clear chips with any of the 20,048 cloud shapes yourself. Both tables are here, so
-- the pairing is a join and the result is a picture.
--
-- Left is the chip as the satellite saw it on its second date. Right is the same scene with a
-- cloud observed somewhere else entirely laid over it, exactly as the masking does: every band
-- of that date set to zero wherever the mask is 1. The mask chosen here covers 34% of the
-- frame, which is about as much as you can blank and still see what the picture was.
--
-- The mask is a scalar subquery, which is what keeps this cheap: one row of
-- hls_gapfill_cloud_masks is read, decoded to a 50,176-element array once, and captured by the
-- lambda. Joining the two tables and then unnesting would copy a blob per canvas pixel.
--
-- Change the WHERE on the mask to pick a different cloud - `cloud_pct BETWEEN 0.3 AND 0.4` for
-- a harder example, or `ORDER BY rand()` for a different one every run.
WITH (
    SELECT reinterpret(substring(mask, 413), 'Array(UInt8)')
    FROM hls_gapfill_cloud_masks
    WHERE mask_id = 'chip_019_078_3_cmask'
) AS cloud
SELECT modulo(i - 1, 896) AS x,
       intDiv(i - 1, 896) AS y,
       rr AS r,
       gg AS g,
       bb AS b
FROM (
    SELECT rs, gs, bs
    FROM (
        WITH 224 AS w, 18 AS nbands, 2 AS zoom, 448 AS panel, 896 AS cw, 448 AS ch, 2 AS whichdate,
             reinterpret(substring(image, 1839), 'Array(Int16)') AS samples,
             (q) -> intDiv(modulo(q, cw), panel) AS side,            -- 0 clear, 1 clouded
             (q) -> intDiv(modulo(intDiv(q, cw), panel), zoom) * w
                  + intDiv(modulo(modulo(q, cw), panel), zoom) AS src,
             (band) -> arrayMap(q -> toUInt8(greatest(0, least(255,
                 if(side(q) = 1 AND cloud[src(q) + 1] = 1, 0,
                    samples[src(q) * nbands + (whichdate - 1) * 6 + band]) * 255 / 2000))),
                 range(cw * ch)) AS channel
        SELECT channel(3) AS rs, channel(2) AS gs, channel(1) AS bs
        FROM hls_gapfill_chips
        WHERE chip_id = 'chip_022_126'
    )
)
ARRAY JOIN rs AS rr, gs AS gg, bs AS bb, arrayEnumerate(rs) AS i
SETTINGS output_format_image_width = 896, output_format_image_height = 448
FORMAT PNG;
