-- How long people watch: for every peer, the number of distinct hours in which any crawl saw it in
-- a channel. PPLive viewers are impatient: most are seen in one hour only.
SELECT
    channel,
    hours_seen,
    count() AS peers,
    round(100 * peers / sum(peers) OVER (PARTITION BY channel), 1) AS percent
FROM
(
    SELECT channel, peer, uniqExact(hour) AS hours_seen
    FROM pplive_snapshots
    GROUP BY channel, peer
)
GROUP BY channel, hours_seen
ORDER BY channel, hours_seen;
