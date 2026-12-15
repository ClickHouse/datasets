-- The log files ClickGems' ingestion loaded more than once, by month: how many hours were affected, the factors seen, and the rows this dataset removed as a result.
SELECT toStartOfMonth(hour) AS month, uniqExact(hour) AS hours, groupUniqArray(factor) AS factors, sum(rows_removed) AS rows_removed
FROM clickgems_downloads_replays
GROUP BY month
ORDER BY month;
