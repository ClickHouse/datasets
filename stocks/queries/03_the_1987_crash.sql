-- Black Monday, 19 October 1987, seen from the inside: every symbol that was trading through it,
-- ranked by how much of itself it lost in a day. The market as a whole fell about 22%.
SELECT
    symbol,
    prev_close,
    price AS close,
    round((price - prev_close) / prev_close * 100, 1) AS pct_change
FROM (
    SELECT
        symbol,
        date,
        price,
        any(price) OVER (PARTITION BY symbol ORDER BY date ROWS BETWEEN 1 PRECEDING AND 1 PRECEDING) AS prev_close
    FROM stocks_daily
    WHERE date BETWEEN '1987-10-15' AND '1987-10-20'
)
WHERE date = '1987-10-19' AND prev_close > 1
ORDER BY pct_change ASC
LIMIT 1000;
