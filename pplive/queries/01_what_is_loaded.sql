-- What is here: the audience of the two channels through the day, China time - the average number
-- of peers one crawl found, hour by hour.
SELECT
    hour,
    channel,
    uniqExact(minute, crawler) AS crawls,
    round(count() / crawls) AS avg_peers_per_crawl,
    uniqExact(peer) AS distinct_peers
FROM pplive_snapshots
GROUP BY hour, channel
ORDER BY hour, channel;
