-- NOAA's "Recent Global Monthly Mean CO2", redrawn by the server as a PNG:
--
--     clickhouse client --database datasets --queries-file 01_recent_global_monthly_mean.sql > recent.png
--
-- The figure at https://gml.noaa.gov/ccgg/trends/global.html: the global monthly mean (red
-- circles) and the same series with the seasonal cycle removed (black squares), from January
-- four years before the latest month. The seasonal swing - about 4 ppm, set by the northern
-- hemisphere's forests - rides on a trend that climbs 2-3 ppm every year.
--
-- Everything is drawn here, in SQL, including the text. A chart is a handful of primitives in
-- pixel coordinates - filled rectangles (the background, the frame, the ticks), line segments,
-- markers and strings - and the bottom half of this query rasterises each kind into (x, y,
-- colour, layer) rows, keeps the topmost layer per pixel and hands the result to FORMAT PNG.
-- The top half is the chart itself, and is the only part that differs between the three
-- figures in this directory.
--
-- The text is the public-domain X11 "fixed" 8x16 font (Uni2-Fixed16 from console-setup), the
-- 95 printable ASCII glyphs as 16 bytes each, one byte per row, most significant bit leftmost.
WITH
    800 AS W, 600 AS H,
    100 AS L, 760 AS R, 72 AS T, 533 AS B,                       -- the plot area, as in NOAA's figure
    (SELECT max(month) FROM noaa_gml_monthly WHERE gas = 'co2' AND site = 'global') AS last,
    (SELECT groupArray((decimal, average, trend)) FROM
        (SELECT decimal, average, trend FROM noaa_gml_monthly
         WHERE gas = 'co2' AND site = 'global' AND month >= toStartOfYear(last) - INTERVAL 4 YEAR
         ORDER BY month)) AS pts,
    (SELECT created FROM noaa_gml_files WHERE file = 'co2/co2_mm_gl.txt') AS created,

    -- Axes. The y range is the data's own, padded by 5%, with a "nice" step: 1, 2 or 5 times a
    -- power of ten, giving about seven ticks.
    pts[1].1 - 0.2 AS x0, pts[-1].1 + 0.2 AS x1,
    arrayConcat(arrayMap(p -> p.2, pts), arrayMap(p -> p.3, pts)) AS ys,
    arrayMin(ys) - 0.05 * (arrayMax(ys) - arrayMin(ys)) AS y0,
    arrayMax(ys) + 0.05 * (arrayMax(ys) - arrayMin(ys)) AS y1,
    (y1 - y0) / 7 AS raw, pow(10, floor(log10(raw))) AS mag,
    multiIf(raw / mag < 1.5, 1, raw / mag < 3.5, 2, raw / mag < 7.5, 5, 10) * mag AS ystep,
    arrayMap(i -> i * ystep, range(toInt64(ceil(y0 / ystep)), toInt64(floor(y1 / ystep)) + 1)) AS yticks,
    arrayMap(i -> i * ystep / 4, range(toInt64(ceil(y0 / ystep * 4)), toInt64(floor(y1 / ystep * 4)) + 1)) AS yminor,
    range(toInt64(ceil(x0)), toInt64(floor(x1)) + 1) AS xticks,
    arrayMap(i -> i / 4, range(toInt64(ceil(x0 * 4)), toInt64(floor(x1 * 4)) + 1)) AS xminor,
    v -> L + (v - x0) / (x1 - x0) * (R - L) AS px,
    v -> B - (v - y0) / (y1 - y0) * (B - T) AS py,

    (0, 0, 0) AS black, (255, 255, 255) AS white, (230, 0, 0) AS red, (120, 120, 120) AS grey,

    -- The primitives. rect: (x0, y0, x1, y1, colour, layer), inclusive. seg: (x0, y0, x1, y1,
    -- brush radius, colour, layer). dot: (x, y, radius, square?, fill, edge, edge width, layer).
    -- text: (string, x, y, scale, alignment 0 left .. 1 right, rotated?, colour, layer, bold?),
    -- with y the vertical centre of the line. Bold is each glyph OR-ed with itself shifted one
    -- column right, which is how the X11 fonts make their own bold variants.
    (a, b, c, d, col, z) -> (toFloat64(a), toFloat64(b), toFloat64(c), toFloat64(d), col, toUInt8(z)) AS rect,
    arrayConcat(
        [rect(0, 0, W - 1, H - 1, white, 0),
         rect(L, T, R, T, black, 6), rect(L, B, R, B, black, 6), rect(L, T, L, B, black, 6), rect(R, T, R, B, black, 6)],
        arrayFlatten(arrayMap(v -> [rect(L, py(v), L + 7, py(v), black, 6), rect(R - 7, py(v), R, py(v), black, 6)], yticks)),
        arrayFlatten(arrayMap(v -> [rect(L, py(v), L + 3, py(v), black, 6), rect(R - 3, py(v), R, py(v), black, 6)], yminor)),
        arrayFlatten(arrayMap(v -> [rect(px(v), B - 7, px(v), B, black, 6), rect(px(v), T, px(v), T + 7, black, 6)], xticks)),
        arrayFlatten(arrayMap(v -> [rect(px(v), B - 3, px(v), B, black, 6), rect(px(v), T, px(v), T + 3, black, 6)], xminor))) AS rects,
    arrayConcat(
        arrayMap(p -> (px(p.1.1), py(p.1.3), px(p.2.1), py(p.2.3), 1., black, toUInt8(2)), arrayZip(arrayPopBack(pts), arrayPopFront(pts))),
        arrayMap(p -> (px(p.1.1), py(p.1.2), px(p.2.1), py(p.2.2), 1., red, toUInt8(4)), arrayZip(arrayPopBack(pts), arrayPopFront(pts)))) AS segs,
    arrayConcat(
        arrayMap(p -> (px(p.1), py(p.3), 2.5, 1, black, black, 0., toUInt8(3)), pts),
        arrayMap(p -> (px(p.1), py(p.2), 4.5, 0, red, black, 1.2, toUInt8(5)), pts)) AS dots,
    arrayConcat(
        arrayMap(v -> (toString(v), toFloat64(L - 10), py(v), toUInt8(1), 1., 0, black, toUInt8(7), 0), yticks),
        arrayMap(v -> (toString(v), px(v), toFloat64(B + 18), toUInt8(1), 0.5, 0, black, toUInt8(7), 0), xticks),
        [('Recent Global Monthly Mean CO', (L + R) / 2 - 4, 45., toUInt8(2), 0.5, 0, black, toUInt8(7), 0),
         ('2', (L + R) / 2 + 29 * 8, 54., toUInt8(1), 0., 0, black, toUInt8(7), 1),
         ('Year', (L + R) / 2, toFloat64(H - 22), toUInt8(1), 0.5, 0, black, toUInt8(7), 1),
         ('CO2 mole fraction (ppm)', 38., (T + B) / 2, toUInt8(1), 0.5, 1, black, toUInt8(7), 0),
         (formatDateTime(created, '%Y-%M-%d'), toFloat64(R + 14), toFloat64(B), toUInt8(1), 0., 1, grey, toUInt8(7), 0)]) AS texts,

    reinterpret(unhex('000000000000000000000000000000000000000008080808080808000808000000002222222200000000000000000000000000001212127E24247E484848000000000000083E4948380E09493E08000000000000314A4A340808162929460000000000001C222214182945424639000000000808080800000000000000000000000000040808101010101010080804000000002010100808080808081010200000000000000008492A1C2A49080000000000000000000808087F080808000000000000000000000000000000180808100000000000000000003C000000000000000000000000000000000000181800000000000002020408081010204040000000000000182442464A52624224180000000000000818280808080808083E0000000000003C4242020C102040407E0000000000003C4242021C020242423C000000000000040C142444447E0404040000000000007E4040407C020202423C0000000000001C2040407C424242423C0000000000007E0202040404080808080000000000003C4242423C424242423C0000000000003C4242423E02020204380000000000000000181800000018180000000000000000001818000000180808100000000000000204081020100804020000000000000000007E0000007E0000000000000000004020100804081020400000000000003C4242020408080008080000000000001C224A565252524E201E00000000000018242442427E424242420000000000007C4242427C424242427C0000000000003C42424040404042423C000000000000784442424242424244780000000000007E4040407C404040407E0000000000007E4040407C40404040400000000000003C424240404E4242463A000000000000424242427E42424242420000000000003E08080808080808083E0000000000001F040404040404444438000000000000424448506060504844420000000000004040404040404040407E000000000000424266665A5A4242424200000000000042626252524A4A4646420000000000003C42424242424242423C0000000000007C4242427C40404040400000000000003C4242424242425A663C0300000000007C4242427C48444442420000000000003C424240300C0242423C0000000000007F0808080808080808080000000000004242424242424242423C00000000000041414122222214140808000000000000424242425A5A6666424200000000000042422424181824244242000000000000414122221408080808080000000000007E02020408102040407E00000000000E080808080808080808080E0000000000404020101008080402020000000000701010101010101010101070000000182442000000000000000000000000000000000000000000000000007F00002010080000000000000000000000000000000000003C42023E4242463A00000000004040405C6242424242625C00000000000000003C4240404040423C00000000000202023A4642424242463A00000000000000003C42427E4040423C00000000000C1010107C10101010101000000000000000023A44444438203C42423C0000004040405C624242424242420000000000080800180808080808083E00000000000404000C04040404040404483000000040404044485060504844420000000000180808080808080808083E0000000000000000764949494949494900000000000000005C6242424242424200000000000000003C4242424242423C00000000000000005C6242424242625C40400000000000003A4642424242463A02020000000000005C6242404040404000000000000000003C4240300C02423C0000000000001010107C10101010100C0000000000000000424242424242463A00000000000000004242422424241818000000000000000041494949494949360000000000000000424224181824424200000000000000004242424242261A02023C0000000000007E0204081020407E00000000000C10100808102010080810100C000008080808080808080808080808080000003008081010080408101008083000000031494600000000000000000000'), 'Array(UInt8)') AS font

-- The rasteriser. Nothing below this line knows what the chart is.
SELECT x, y, c.1 AS r, c.2 AS g, c.3 AS b
FROM
(
    SELECT toInt32(round(px_)) AS x, toInt32(round(py_)) AS y, argMax(col, z) AS c
    FROM
    (
        -- Rectangles, one row per pixel.
        SELECT toFloat64(xx) AS px_, toFloat64(yy) AS py_, q.5 AS col, q.6 AS z
        FROM (SELECT arrayJoin(rects) AS q)
        ARRAY JOIN range(toInt32(round(q.1)), toInt32(round(q.3)) + 1) AS xx
        ARRAY JOIN range(toInt32(round(q.2)), toInt32(round(q.4)) + 1) AS yy

        UNION ALL
        -- Segments: sampled twice per pixel of length, each sample stamped with a round brush.
        SELECT s.1 + (s.3 - s.1) * i / n + o.1, s.2 + (s.4 - s.2) * i / n + o.2, s.6, s.7
        FROM (SELECT arrayJoin(segs) AS s, greatest(1, toUInt32(2 * greatest(abs(s.3 - s.1), abs(s.4 - s.2)))) AS n)
        ARRAY JOIN range(n + 1) AS i
        ARRAY JOIN arrayFilter(o -> o.1 * o.1 + o.2 * o.2 <= s.5 * s.5,
                               arrayFlatten(arrayMap(dx -> arrayMap(dy -> (dx, dy), range(-3, 4)), range(-3, 4)))) AS o

        UNION ALL
        -- Markers: a circle or a square, with an edge of the given width.
        SELECT m.1 + o.1, m.2 + o.2,
               if(if(m.4 = 1, greatest(abs(o.1), abs(o.2)), sqrt(o.1 * o.1 + o.2 * o.2)) > m.3 - m.7, m.6, m.5), m.8
        FROM (SELECT arrayJoin(dots) AS m)
        ARRAY JOIN arrayFilter(o -> if(m.4 = 1, greatest(abs(o.1), abs(o.2)), sqrt(o.1 * o.1 + o.2 * o.2)) <= m.3,
                               arrayFlatten(arrayMap(dx -> arrayMap(dy -> (dx, dy), range(-6, 7)), range(-6, 7)))) AS o

        UNION ALL
        -- Text: u runs along the string and v down it, both in output pixels; a rotated string
        -- reads from bottom to top, like a y-axis label.
        -- The origin is floored before the glyph offsets are added: left at x.5, round() would
        -- round half to even and fold neighbouring glyph columns into one pixel.
        SELECT if(t.6 = 1, floor(t.2 - 8 * t.4) + v, floor(t.2 - t.5 * w) + u),
               if(t.6 = 1, floor(t.3 + t.5 * w) - u, floor(t.3 - 8 * t.4) + v), t.7, t.8
        FROM (SELECT arrayJoin(texts) AS t, length(t.1) * 8 * t.4 AS w)
        ARRAY JOIN range(toUInt32(w)) AS u
        ARRAY JOIN range(16 * t.4) AS v
        WHERE bitTest(font[(ascii(substring(t.1, intDiv(u, 8 * t.4) + 1, 1)) - 32) * 16 + intDiv(v, t.4) + 1] AS row,
                      7 - intDiv(u % (8 * t.4), t.4) AS bit)
           OR (t.9 = 1 AND bit < 7 AND bitTest(row, least(bit + 1, 7)))
    )
    WHERE x >= 0 AND x < W AND y >= 0 AND y < H
    GROUP BY x, y
)
SETTINGS output_format_image_width = 800, output_format_image_height = 600
FORMAT PNG;
