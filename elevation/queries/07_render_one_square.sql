-- One square of ground as a shaded relief map, drawn from its height array.
--
--     clickhouse client --database datasets --queries-file 07_render_one_square.sql > relief.png
--
-- 600 x 600 heights become a 600 x 600 image, one pixel per sample - no scaling, because the
-- canvas is set to the raster rather than the other way round.
--
-- It is hillshade, not just colour. A hypsometric tint alone makes a mountain range look like a
-- stain; what makes relief legible is lighting it. The slope is the difference between a pixel
-- and its neighbour to the west and to the north, and the shade is how much that slope faces a
-- sun in the north-west - the direction cartographers always use, because a light from the
-- south-east makes valleys read as ridges to most people.
--
-- The array is never array joined with the row. The three channels are built as arrays while the
-- row is still one row; only they are unnested.
SELECT modulo(i - 1, 600) AS x,
       intDiv(i - 1, 600) AS y,
       rr AS r, gg AS g, bb AS b
FROM (
    SELECT rs, gs, bs
    FROM (
        WITH 600 AS n,
             elevation AS e,
             -- Height at a pixel, ignoring voids and the composite's stray samples.
             (k) -> if(e[k + 1] > -12000 AND e[k + 1] < 9000, e[k + 1], 0) AS h,
             -- Slope towards a north-west sun: the drop to the pixel west of this one plus the
             -- drop to the pixel north of it. THE COEFFICIENT HAS TO BE SMALL. In the Himalaya
             -- neighbouring samples differ by tens of metres, so anything stronger than about
             -- 0.015 drives every pixel to one clamp or the other and the relief comes out as
             -- black-and-white noise instead of a landscape.
             (k) -> (h(k) - h(if(modulo(k, n) = 0, k, k - 1))) + (h(k) - h(if(k < n, k, k - n))) AS nw,
             (k) -> greatest(0.45, least(1.40, 1.0 + nw(k) * 0.012)) AS shade,
             (c0, c1, t) -> c0 + (c1 - c0) * greatest(0, least(1, t)) AS mix,
             -- A hypsometric tint that spans the whole range of land rather than saturating at
             -- 1,500 m: green lowland, tan upland, and white only near the top of the planet.
             (k, lo, mid, hi) -> if(h(k) < 0, mix(lo * 0.18, lo, (h(k) + 5000) / 5000),
                 if(h(k) < 2600, mix(lo, mid, h(k) / 2600), mix(mid, hi, (h(k) - 2600) / 6200))) AS ramp,
             (k) -> ramp(k, 70, 186, 250) AS cr,
             (k) -> ramp(k, 132, 158, 250) AS cg,
             (k) -> ramp(k, 92, 112, 252) AS cb
        SELECT arrayMap(k -> toUInt8(greatest(0, least(255, cr(k) * shade(k)))), range(n * n)) AS rs,
               arrayMap(k -> toUInt8(greatest(0, least(255, cg(k) * shade(k)))), range(n * n)) AS gs,
               arrayMap(k -> toUInt8(greatest(0, least(255, cb(k) * shade(k)))), range(n * n)) AS bs
        FROM elevation_tiles
        -- The square holding the summit of Everest.
        WHERE lat BETWEEN 27.9 AND 28.1 AND lon BETWEEN 86.8 AND 87.0
        ORDER BY max_m DESC
        LIMIT 1
    )
)
ARRAY JOIN rs AS rr, gs AS gg, bs AS bb, arrayEnumerate(rs) AS i
SETTINGS output_format_image_width = 600, output_format_image_height = 600
FORMAT PNG;
