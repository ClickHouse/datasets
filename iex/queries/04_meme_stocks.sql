-- January 2021, when GameStop went from $17 to $483 and back. Daily volume and range on IEX.
SELECT date,
       symbol,
       count() AS trades,
       formatReadableQuantity(sum(size)) AS shares,
       round(min(price), 2) AS low,
       round(max(price), 2) AS high,
       round(argMax(price, time), 2) AS last
FROM iex_trades
WHERE symbol IN ('GME', 'AMC', 'BB') AND date BETWEEN '2021-01-11' AND '2021-02-05'
GROUP BY date, symbol
ORDER BY date, symbol;
