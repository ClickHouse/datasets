-- What America actually trades. The twenty-five most-traded symbols on IEX by year, which is a
-- decade of changing fashion: the index funds are always there, the individual names are not.
SELECT year, symbol, trades, shares
FROM (
    SELECT toYear(date) AS year, symbol,
           formatReadableQuantity(count()) AS trades,
           formatReadableQuantity(sum(size)) AS shares,
           row_number() OVER (PARTITION BY toYear(date) ORDER BY count() DESC) AS rank
    FROM iex_trades
    GROUP BY year, symbol
)
WHERE rank <= 25
ORDER BY year, rank;
