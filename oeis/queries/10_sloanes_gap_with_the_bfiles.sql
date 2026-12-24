-- Sloane's Gap over the b-files: every integer to 5,000,000, and here the gap is real.
--
--     clickhouse client --database datasets --queries-file 10_sloanes_gap_with_the_bfiles.sql > gap.png
--
-- The same picture as [`09`](09_sloanes_gap.sql), from `oeis_bfiles` instead of `oeis`: over a
-- billion terms rather than 18 million, so it reaches five hundred times further. Across the
-- bottom is the integer, up the side is how many sequences contain it, on a log scale, and the
-- color is how many integers share the pixel.
--
-- The narrow band above the gap is the primes. Between 90,000 and 104,000 a typical prime is in
-- about 1,400 sequences and a typical composite number in about 380.
--
-- The band goes down in steps, and the steps are an artifact of the b-files: many of them stop at
-- 10,000 terms, so a list of primes ends at 104,729, the 10,000th prime, and every prime after it
-- is in fewer sequences. The horizontal lines at the bottom are the small counts: one sequence,
-- two, three.
WITH getSetting('output_format_image_width') AS w, getSetting('output_format_image_height') AS h, 5000000 AS topn,
     pts AS
     (
         SELECT toUInt32(value) AS n, uniqExact(a_number) AS seqs,
                log(1 + seqs) / max(log(1 + seqs)) OVER () AS height
         FROM oeis_bfiles WHERE value BETWEEN 1 AND topn GROUP BY n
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
SETTINGS output_format_image_width = 4096, output_format_image_height = 2048;
