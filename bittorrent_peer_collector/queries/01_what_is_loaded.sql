-- What is here: the five sources the collector asked once a second for 25 hours, how many replies
-- each gave and how many different peers each revealed.
SELECT
    source,
    count() AS replies,
    min(time) AS first_reply,
    max(time) AS last_reply,
    round(avg(length(peers)), 1) AS avg_peers_per_reply,
    uniqExactArray(peers) AS distinct_peers,
    round(avg(seeders)) AS avg_seeders,
    round(avg(leechers)) AS avg_leechers
FROM bittorrent_peer_collector_replies
GROUP BY source
ORDER BY distinct_peers DESC;
