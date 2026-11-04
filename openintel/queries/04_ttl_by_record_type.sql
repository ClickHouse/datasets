-- What TTL operators actually set, by record type. The round numbers are the defaults of whatever
-- software or control panel they used, and the shape of this histogram is mostly a census of those.
SELECT
    response_type,
    response_ttl AS ttl,
    count() AS records
FROM openintel_fdns
WHERE response_type IN ('A', 'AAAA', 'MX', 'NS', 'TXT') AND response_ttl > 0
GROUP BY response_type, ttl
ORDER BY records DESC
LIMIT 1000;
