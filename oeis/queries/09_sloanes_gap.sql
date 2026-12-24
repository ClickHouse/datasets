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
-- upper cloud is plainly there; the empty band is not, any more. It comes back when the b-files
-- are counted: see [`10`](10_sloanes_gap_with_the_bfiles.sql).
--
-- The color is the number of integers in the pixel, on a log scale.
WITH getSetting('output_format_image_width') AS w, getSetting('output_format_image_height') AS h, 10000 AS topn,
     pts AS
     (
         SELECT toUInt32(value) AS n, uniqExact(a_number) AS seqs,
                log(1 + seqs) / max(log(1 + seqs)) OVER () AS height
         FROM oeis WHERE value BETWEEN 1 AND topn GROUP BY n
     ),
     dots AS
     (
         SELECT toUInt16(least(w - 1, floor((n - 1) / topn * w))) AS x,
                toUInt16((h - 1) - floor(height * (h - 4)) - 2) AS y,
                log(count()) AS c
         FROM pts
         GROUP BY x, y
     ),
     c / max(c) OVER () AS cn
SELECT x, y,
       toUInt8(least(255, 192 + 255 * cn)) AS r,
       toUInt8(least(255, 96  + 255 * cn)) AS g,
       toUInt8(least(255, 64  + 255 * cn)) AS b
FROM dots
FORMAT PNG
SETTINGS output_format_image_width = 1000, output_format_image_height = 500;
