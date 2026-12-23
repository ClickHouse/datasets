-- Every trading halt IEX published, by month. March 2020 is visible from orbit.
--
-- The payload is kept as published, hex encoded. The byte after the message type is the status -
-- 'H' halted, 'O' order acceptance period, 'P' paused, 'T' trading - and the last four bytes are
-- the reason.
SELECT toYYYYMM(date) AS month,
       countIf(substring(unhex(payload), 2, 1) = 'H') AS halts,
       uniqExactIf(symbol, substring(unhex(payload), 2, 1) = 'H') AS symbols_halted
FROM iex_events
WHERE kind = 'trading_status'
GROUP BY month
HAVING halts > 0
ORDER BY halts DESC
LIMIT 1000;
