-- The most played songs in the database. Views are YouTube plays at the moment the dump was taken,
-- counted on the video that carries the song, so this is a chart of what the platform has served
-- rather than of what was bought.
SELECT
    t.title AS track,
    any(a.name) AS artist,
    any(al.title) AS album,
    t.views,
    formatReadableTimeDelta(t.runtime_seconds) AS runtime
FROM omdb_tracks AS t
LEFT JOIN omdb_artist_track AS at ON at.track_id = t.id
LEFT JOIN omdb_artists AS a ON a.id = at.artist_id
LEFT JOIN omdb_albums AS al ON al.id = t.album
WHERE t.views > 0
GROUP BY t.id, t.title, t.views, t.runtime_seconds
ORDER BY t.views DESC
LIMIT 1000;
