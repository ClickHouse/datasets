-- The declared crawler flag against how the traffic actually behaves. A client reading thousands of
-- filers a day is a crawler whether or not it says so, and most of them do not.
SELECT
    crawler AS declares_crawler,
    count() AS requests,
    uniqExact(ip) AS clients,
    round(count() / uniqExact(ip)) AS requests_per_client,
    round(avg(uniq_ciks), 1) AS avg_filers_per_client
FROM (
    SELECT ip, crawler, count() AS c, uniqExact(cik) AS uniq_ciks
    FROM datasets.edgar_logs
    GROUP BY ip, crawler
)
GROUP BY crawler
ORDER BY crawler;
