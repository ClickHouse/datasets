-- The largest swarms of the six weeks: the highest seeder + leecher count any tracker reported for
-- a torrent, with the feed it was posted in.
SELECT
    t.name,
    t.source,
    t.category,
    max(s.num_complete + s.num_incomplete) AS peak_swarm,
    max(s.num_complete) AS peak_seeders,
    max(s.num_incomplete) AS peak_leechers,
    min(s.created) AS first_poll
FROM bittorrent_user_activity_torrent_snapshots AS s
INNER JOIN bittorrent_user_activity_torrents AS t ON t.id = s.torrent_id
GROUP BY t.id, t.name, t.source, t.category
ORDER BY peak_swarm DESC
LIMIT 1000;
