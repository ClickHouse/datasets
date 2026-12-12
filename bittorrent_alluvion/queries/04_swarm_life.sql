-- The life of a swarm: average seeders and leechers by days since the torrent was registered, over
-- every torrent registered after the measurement began.
SELECT
    tracker,
    intDiv(dateDiff('hour', uploaded, server_time), 24) AS day_of_life,
    uniqExact(info_hash) AS torrents,
    round(avg(complete), 1) AS avg_seeders,
    round(avg(incomplete), 1) AS avg_leechers
FROM bittorrent_alluvion_listings
WHERE uploaded >= '2003-10-24' AND day_of_life BETWEEN 0 AND 30
GROUP BY tracker, day_of_life
ORDER BY tracker, day_of_life
FORMAT Chart
SETTINGS chart_x = 'day_of_life', chart_y = 'avg_seeders';
