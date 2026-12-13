-- Where the peers were: the countries of the 3.57 million peers, and how far along their downloads
-- were when the crawler looked.
SELECT
    p.country,
    uniqExact(p.id) AS peers,
    round(avg(s.progress), 3) AS avg_progress,
    round(countIf(s.progress = 1) / count(), 3) AS share_of_readings_complete
FROM bittorrent_user_activity_peer_snapshots AS s
INNER JOIN bittorrent_user_activity_peers AS p ON p.id = s.peer_id
WHERE p.country != ''
GROUP BY p.country
ORDER BY peers DESC
LIMIT 1000;
