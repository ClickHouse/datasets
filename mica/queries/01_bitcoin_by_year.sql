-- Bitcoin in dollars on Bitstamp, year by year since 2011.
SELECT toYear(time) AS year, argMin(open, time) AS first, min(low) AS low, max(high) AS high,
       argMax(close, time) AS last, round(sum(volume)) AS bitcoins
FROM mica_candles
WHERE venue = 'bitstamp' AND market = 'btcusd'
GROUP BY year
ORDER BY year;
