-- What is here: torrents found in the DHT each month of the crawl, and how much data they hold.
SELECT
    toStartOfMonth(t.discovered_on) AS month,
    count() AS torrents,
    sum(t.total_size) AS bytes,
    formatReadableSize(bytes) AS size
FROM magnetdb_torrents AS t
GROUP BY month
ORDER BY month;
