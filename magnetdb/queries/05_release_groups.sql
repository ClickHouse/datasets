-- The release groups (encoders) behind the most video files, and what codec and source they use.
SELECT
    encoder,
    count() AS video_files,
    uniqExact(torrent_id) AS torrents,
    topK(1)(codec)[1] AS usual_codec,
    topK(1)(quality)[1] AS usual_source,
    min(toYear(t.discovered_on)) AS first_seen,
    max(toYear(t.discovered_on)) AS last_seen
FROM magnetdb_files AS f
INNER JOIN magnetdb_torrents AS t ON t.id = f.torrent_id
WHERE f.isVideo AND encoder IS NOT NULL
GROUP BY encoder
ORDER BY video_files DESC
LIMIT 1000;
