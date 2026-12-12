-- How fast does crawling reveal a swarm? The cumulative number of distinct peers each source had
-- returned, hour by hour. A tracker hands out at most 50 random peers per answer, so it takes many
-- requests to see the whole swarm; the DHT returns far more per lookup.
SELECT
    source,
    hour,
    max(seen) AS distinct_peers_so_far
FROM
(
    SELECT
        source,
        dateDiff('hour', toDateTime('2016-05-09 08:00:00', 'UTC'), time) AS hour,
        uniqExactArray(peers) OVER (PARTITION BY source ORDER BY time
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS seen
    FROM bittorrent_peer_collector_replies
)
GROUP BY source, hour
ORDER BY source, hour
FORMAT Chart
SETTINGS chart_x = 'hour';
