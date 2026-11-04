-- Every trading halt IEX published, by year and symbol. March 2020 is visible from orbit.
--
-- The payload is kept as published; byte 18 of a trading status message is the status itself -
-- 'H' halted, 'O' order acceptance period, 'P' pre-cross, 'T' trading.
SELECT toYYYYMM(date) AS month,
       countIf(substring(unhex(payload), 19, 1) = 'H') AS halts,
       uniqExactIf(symbol, substring(unhex(payload), 19, 1) = 'H') AS symbols_halted
FROM iex_events
WHERE kind = 'trading_status'
GROUP BY month
HAVING halts > 0
ORDER BY halts DESC
LIMIT 1000;
