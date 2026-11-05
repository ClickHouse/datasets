-- How the encyclopedia describes itself.
--
-- A few of the keywords worth knowing:
--
-- - `nonn` — all terms are non-negative
-- - `easy` — easy to compute
-- - `core` — one of the sequences the OEIS is built around
-- - `base` — depends on writing the numbers in base ten
-- - `tabl` — really a triangle read by rows
-- - `dead` — superseded or erroneous
SELECT keyword,
       count() AS sequences,
       round(100 * count() / (SELECT uniqExact(a_number) FROM oeis_keywords), 1) AS pct_of_all
FROM oeis_keywords
GROUP BY keyword
ORDER BY sequences DESC
LIMIT 1000;
