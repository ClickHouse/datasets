-- Warehouses resize. serverCount is how many servers a query actually got, so a warehouse whose
-- queries saw several different counts is one that scaled during the fortnight - the elasticity
-- the paper is about, measured rather than claimed.
SELECT
    warehouse_id,
    count() AS queries,
    uniqExact(server_count) AS distinct_server_counts,
    min(server_count) AS min_servers,
    max(server_count) AS max_servers,
    round(quantile(0.5)(duration_total)) AS median_ms
FROM snowset_queries
WHERE server_count > 0
GROUP BY warehouse_id
HAVING queries > 10000 AND distinct_server_counts > 1
ORDER BY max_servers - min_servers DESC LIMIT 1000;
