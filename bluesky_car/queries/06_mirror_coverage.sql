-- What the mirror covers, by host. The network is mostly Bluesky's own PDS fleet plus a long tail of
-- self-hosted servers, and this sample walks them round-robin rather than draining one.
SELECT
    pds,
    count() AS repositories,
    sum(record_count) AS records,
    formatReadableSize(sum(car_bytes)) AS mirrored,
    countIf(notEmpty(error)) AS failed
FROM bluesky_car_repos FINAL
GROUP BY pds
ORDER BY repositories DESC
LIMIT 1000;
