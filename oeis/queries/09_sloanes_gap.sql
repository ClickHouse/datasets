-- Sloane's Gap: every integer to 10,000, against the number of sequences containing it.
--
--     clickhouse client --database datasets --queries-file 09_sloanes_gap.sql > gap.png
--
-- Drawn by the server as a PNG. Each dot is one integer: across the bottom its value, up the
-- side how many of the 400,379 sequences contain it, on a log scale. The dense band falling
-- left to right is most numbers - the larger a number, the fewer sequences reach it. Scattered
-- well above the band are the interesting ones, the powers and factorials and highly composite
-- numbers that [`08`](08_interesting_numbers.sql) lists; 65536 is in 1,555 sequences where its
-- neighbours manage four.
--
-- On the gap itself, this plot is honest rather than flattering. Gauvrit, Delahaye and Zenil
-- described the two clouds in 2011 as separated by a band almost empty of points, and on the
-- OEIS of that time they were. The encyclopedia has roughly doubled since - 400,379 sequences
-- here against about 200,000 then - and the space between the clouds has filled in. Detrending
-- against the local median leaves a single-peaked distribution with a long upper tail and only
-- a slight dip around four times the neighbourhood median, not two separated populations. The
-- upper cloud is plainly there; the empty band is not, any more.
WITH 1400 AS w, 800 AS h, 10000 AS top,
     pts AS
     (
         SELECT toUInt32(value) AS n, uniqExact(a_number) AS seqs
         FROM oeis WHERE value BETWEEN 1 AND top GROUP BY n
     ),
     -- The vertical range is taken from the data rather than assumed, so the plot still fills
     -- the canvas if `top` is changed.
     (SELECT (min(log10(seqs)), max(log10(seqs))) FROM pts) AS yr,
     dots AS
     (
         SELECT toInt32(least(w - 1, floor((n - 1) / top * w))) AS x0,
                toInt32((h - 1) - floor((log10(seqs) - yr.1) / (yr.2 - yr.1) * (h - 4)) - 2) AS y0
         FROM pts
     ),
     -- Collected into one array so the set is built once: a WITH subquery is inlined rather
     -- than materialised, and reading `dots` twice would scan the table twice.
     (SELECT groupArray((x0, y0)) FROM dots) AS cells,
     -- A single pixel per integer is too faint to see against 1.1 million black ones, so each
     -- dot is a 2x2 block. Where blocks overlap the pixel is brighter, which is what draws the
     -- dense band apart from the scatter above it.
     px AS
     (
         SELECT toUInt16(least(w - 1, greatest(0, t.1 + d.1))) AS x,
                toUInt16(least(h - 1, greatest(0, t.2 + d.2))) AS y,
                count() AS c
         FROM (SELECT arrayJoin(cells) AS t)
         ARRAY JOIN [(0, 0), (1, 0), (0, 1), (1, 1)] AS d
         GROUP BY x, y
     )
SELECT x, y,
       toUInt8(least(255., 90 + 55 * toFloat64(c))) AS r,
       toUInt8(least(255., 90 + 55 * toFloat64(c))) AS g,
       toUInt8(least(255., 110 + 50 * toFloat64(c))) AS b
FROM px
ORDER BY y, x
FORMAT PNG
SETTINGS output_format_image_width = 1400, output_format_image_height = 800;
