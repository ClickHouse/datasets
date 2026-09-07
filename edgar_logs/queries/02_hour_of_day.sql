-- The daily rhythm. Times are US/Eastern, where EDGAR runs - filings become public at 06:00 and the
-- 17:30 cutoff ends the acceptance window, and both show up in the reading.
SELECT
    toHour(time) AS hour,
    count() AS requests,
    round(countIf(crawler) / count(), 4) AS crawler_share,
    bar(count(), 0, max(count()) OVER (), 60) AS chart
FROM datasets.edgar_logs
GROUP BY hour
ORDER BY hour;
