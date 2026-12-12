-- The swarm through the day as the four trackers saw it: seeders and leechers each reported, in
-- ten-minute steps. The trackers disagree, because each knows only the peers that announce to it.
SELECT
    toStartOfInterval(time, INTERVAL 10 MINUTE) AS t,
    source,
    round(avg(seeders)) AS seeders,
    round(avg(leechers)) AS leechers
FROM bittorrent_peer_collector_replies
WHERE NOT is_dht
GROUP BY t, source
ORDER BY t, source
FORMAT Chart
SETTINGS chart_y = 'leechers';
