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
--
-- FORMAT PNG places each row at its `x` and `y`, in any order, and leaves the rest black.
WITH uniqExact(a_number) AS seqs
SELECT toUInt16((value - 1) / 10) AS x,
       toUInt16(499 * (1 - log(seqs) / max(log(seqs)) OVER ())) AS y,
       255 AS v
FROM oeis
WHERE value BETWEEN 1 AND 10000
GROUP BY value
FORMAT PNG
SETTINGS output_format_image_width = 1000, output_format_image_height = 500;
