-- The shape of a trading day: the opening burst, the lunchtime lull, and the enormous closing
-- minute, which is the auction everybody now trades in.
--
-- Bucketed by minute of the UTC day across a year. The regular session moves an hour with US
-- daylight saving, so this is deliberately one season.
SELECT toHour(time) * 60 + toMinute(time) AS utc_minute,
       formatReadableQuantity(count()) AS trades,
       formatReadableQuantity(sum(size)) AS shares
FROM iex_trades
WHERE date BETWEEN '2024-06-01' AND '2024-08-31'
GROUP BY utc_minute
HAVING count() > 10000
ORDER BY utc_minute;
