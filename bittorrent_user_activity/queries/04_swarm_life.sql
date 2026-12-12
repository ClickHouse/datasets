-- The life of a swarm: seeders and leechers the trackers reported, by hours since the torrent was
-- posted, averaged over every followed torrent from The Pirate Bay and Mininova.
SELECT
    t.source,
    intDiv(dateDiff('hour', t.created, s.created), 6) * 6 AS hours_since_posted,
    uniqExact(s.torrent_id) AS torrents,
    round(avg(s.num_complete), 1) AS avg_seeders,
    round(avg(s.num_incomplete), 1) AS avg_leechers
FROM bittorrent_user_activity_torrent_snapshots AS s
INNER JOIN bittorrent_user_activity_torrents AS t ON t.id = s.torrent_id
WHERE hours_since_posted < 168
GROUP BY t.source, hours_since_posted
ORDER BY t.source, hours_since_posted
FORMAT Chart
SETTINGS chart_x = 'hours_since_posted', chart_y = 'avg_seeders';
