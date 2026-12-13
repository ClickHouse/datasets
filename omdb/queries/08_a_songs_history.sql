-- What the database knows about the songs it has served most: album and year, who performed them,
-- who guested, and the YouTube videos that carry them.
WITH top AS (SELECT id, title, album, runtime_seconds, views, playback_clean
             FROM omdb_tracks ORDER BY views DESC LIMIT 1000)
SELECT
    t.title,
    al.title AS album,
    al.year,
    t.runtime_seconds,
    t.views,
    performers.names AS performed_by,
    guests.names AS featuring,
    p.audio_ytid,
    p.video_ytid
FROM top AS t
LEFT JOIN omdb_albums AS al ON al.id = t.album
LEFT JOIN omdb_playbacks AS p ON p.id = t.playback_clean
LEFT JOIN (
    SELECT at.track_id, groupArray(a.name) AS names
    FROM omdb_artist_track AS at
    INNER JOIN omdb_artists AS a ON a.id = at.artist_id
    WHERE at.track_id IN (SELECT id FROM top) GROUP BY at.track_id) AS performers ON performers.track_id = t.id
LEFT JOIN (
    SELECT f.track_id, groupArray(a.name) AS names
    FROM omdb_features_track AS f
    INNER JOIN omdb_artists AS a ON a.id = f.artist_id
    WHERE f.track_id IN (SELECT id FROM top) GROUP BY f.track_id) AS guests ON guests.track_id = t.id
ORDER BY t.views DESC;
