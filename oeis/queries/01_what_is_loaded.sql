-- What is in here, and the reason there are two value columns: the terms that outgrow a 256-bit
-- integer. 2,006 of 17.8 million, and the largest has 285 digits.
SELECT count() AS terms,
       uniqExact(a_number) AS sequences,
       countIf(value IS NULL) AS too_big_for_int256,
       round(100 * countIf(value IS NULL) / count(), 4) AS pct,
       max(length(value_str)) AS longest_term_digits,
       min(n) AS lowest_index,
       max(n) AS highest_index
FROM oeis;
