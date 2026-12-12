-- 2020-03-16: the Dow fell 13% and the market-wide circuit breaker tripped at the open. SPY,
-- minute by minute, as IEX saw it.
--
-- Times are UTC. The regular session that day ran 13:30-20:00 UTC, and the level-1 halt fired in
-- the first minute.
SELECT toStartOfMinute(time) AS minute,
       count() AS trades,
       sum(size) AS shares,
       round(sum(price * size) / sum(size), 2) AS vwap,
       round(min(price), 2) AS low,
       round(max(price), 2) AS high
FROM iex_trades
WHERE symbol = 'SPY' AND date = '2020-03-16'
GROUP BY minute
ORDER BY minute
FORMAT Chart
SETTINGS chart_y = 'vwap, low, high';
