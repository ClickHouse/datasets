-- Which integers are interesting, measured by how many sequences bother to contain them.
--
-- Each number is compared against the median of its own block of a thousand, because the count
-- falls away steeply with size and a raw ranking would just list the small numbers. What is
-- left is the numbers that are in the encyclopedia far more than their neighbours are, and
-- they are not a random selection:
--
-- - `65536` and `32768` and `16384` — the powers of two
-- - `40320` — 8 factorial
-- - `59049` and `46656` and `78125` — 3^10, 6^6, 5^7
-- - `65537` — the largest known Fermat prime
-- - `65535` — a power of two less one
-- - `55440`, `30240`, `83160` — highly composite, the numbers with an absurd count of divisors
--
-- This is the effect behind Sloane's Gap; [`09`](09_sloanes_gap.sql) draws it.
WITH pts AS
     (
         SELECT toUInt32(value) AS n, uniqExact(a_number) AS sequences
         FROM oeis WHERE value BETWEEN 1000 AND 100000 GROUP BY n
     ),
     med AS (SELECT intDiv(n, 1000) AS block, quantile(0.5)(sequences) AS typical FROM pts GROUP BY block)
SELECT p.n AS n,
       p.sequences AS sequences,
       round(m.typical) AS typical_neighbour,
       round(p.sequences / m.typical, 1) AS times_more
FROM pts p INNER JOIN med m ON intDiv(p.n, 1000) = m.block
WHERE m.typical > 0
ORDER BY times_more DESC
LIMIT 1000;
