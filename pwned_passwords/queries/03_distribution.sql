-- How reuse is distributed: almost everything appears once, and a handful appear tens of millions of
-- times. Buckets by order of magnitude.
SELECT
    pow(10, floor(log10(count)))::UInt64 AS at_least,
    count() AS hashes,
    round(100 * count() / (SELECT count() FROM pwned_passwords), 4) AS pct,
    bar(log10(count()), 0, 10, 50) AS chart
FROM pwned_passwords
GROUP BY at_least
ORDER BY at_least;
