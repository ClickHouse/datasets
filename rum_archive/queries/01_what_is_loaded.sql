-- Coverage by feed: which upstream aggregation, how many days, how many beacons behind them.
SELECT feed, count() AS rows, min(date) AS first_day, max(date) AS last_day,
       uniqExact(date) AS days, formatReadableQuantity(sum(beacons)) AS page_loads
FROM rum_archive_page_loads GROUP BY feed ORDER BY rows DESC;
