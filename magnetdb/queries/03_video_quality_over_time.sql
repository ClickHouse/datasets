-- The resolution of video releases, year by year: how fast 2160p displaced 720p.
SELECT
    toYear(t.discovered_on) AS year,
    f.resolution,
    count() AS video_files,
    round(100 * video_files / sum(video_files) OVER (PARTITION BY year), 1) AS percent
FROM magnetdb_files AS f
INNER JOIN magnetdb_torrents AS t ON t.id = f.torrent_id
WHERE f.isVideo AND f.resolution IN ('480p', '576p', '720p', '1080p', '2160p')
GROUP BY year, f.resolution
ORDER BY year, f.resolution
FORMAT Chart
SETTINGS chart_y = 'percent', chart_series = 'resolution';
