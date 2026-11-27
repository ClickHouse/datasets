-- Why summing valeur_fonciere over rows is wrong. A sale is split into a row per parcel and per building or flat, and every row repeats the price of the whole sale.
--
-- The naive total counts the same euros several times over; collapsing to one row per id_mutation
-- first gives the real value of the market.
SELECT
    year,
    formatReadableQuantity(sum(n)) AS rows,
    formatReadableQuantity(count()) AS sales,
    round(sum(price * n) / 1e9) AS naive_billion_eur,
    round(sum(price) / 1e9) AS real_billion_eur
FROM
(
    SELECT toYear(any(date_mutation)) AS year, count() AS n, any(toFloat64(valeur_fonciere)) AS price
    FROM dvf
    GROUP BY id_mutation
)
GROUP BY year
ORDER BY year;
