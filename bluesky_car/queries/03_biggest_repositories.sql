-- The heaviest accounts in the mirror, and what makes them heavy.
SELECT
    p.did,
    p.record_count,
    formatReadableSize(p.car_bytes) AS car_size,
    countIf(r.collection = 'app.bsky.feed.post') AS posts,
    countIf(r.collection = 'app.bsky.feed.like') AS likes,
    countIf(r.collection = 'app.bsky.graph.follow') AS follows
FROM bluesky_car_repos AS p
INNER JOIN bluesky_car_records AS r ON r.did = p.did
GROUP BY p.did, p.record_count, p.car_bytes
ORDER BY p.record_count DESC
LIMIT 1000;
