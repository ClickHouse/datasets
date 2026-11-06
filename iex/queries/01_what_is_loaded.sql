-- What is in here: every trading day, how much of it came through, and how much was counted and
-- not kept.
--
-- The last column is the reason this dataset is trades and not quotes: about twenty-five quote
-- updates per trade, and the gap widens every year as quoting got faster and trading did not.
SELECT toYear(date) AS year,
       count() AS trading_days,
       formatReadableQuantity(sum(trades)) AS total_trades,
       formatReadableQuantity(sum(quote_updates)) AS quotes_counted_not_loaded,
       round(sum(quote_updates) / sum(trades), 1) AS quotes_per_trade,
       formatReadableSize(sum(bytes)) AS downloaded,
       sum(duplicate_segments) AS retransmissions_dropped
FROM iex_days FINAL
GROUP BY year
ORDER BY year;
