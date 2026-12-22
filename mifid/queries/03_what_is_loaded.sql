-- What was collected from each source on each day.
SELECT date, feed, count() AS trades, uniq(isin) AS instruments, uniqExact(file_time) AS files,
       min(time) AS first_trade, max(time) AS last_trade
FROM mifid_trades
GROUP BY date, feed
ORDER BY date, feed;
