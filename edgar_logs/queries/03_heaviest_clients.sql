-- The heaviest readers. The last octet of each address is anonymised, so this counts /24-ish clients
-- rather than machines, and the top of the list is bulk downloaders rather than people.
SELECT
    ip,
    count() AS requests,
    uniqExact(cik) AS filers_read,
    uniqExact(toDate(time)) AS active_days,
    formatReadableSize(sum(size)) AS downloaded,
    round(countIf(crawler) / count(), 3) AS declared_crawler
FROM datasets.edgar_logs
GROUP BY ip
ORDER BY requests DESC
LIMIT 30;
