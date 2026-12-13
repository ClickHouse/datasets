-- Artists with the most tracks. The top of this list is not who you would expect: it is dominated by
-- the channels that publish continuously - labels, aggregators, karaoke and library-music outfits -
-- which is a fair description of what YouTube's catalogue actually consists of.
SELECT
    a.name AS artist,
    a.subscribers,
    count() AS tracks,
    sum(t.views) AS total_views
FROM omdb_artist_track AS at
INNER JOIN omdb_artists AS a ON a.id = at.artist_id
INNER JOIN omdb_tracks AS t ON t.id = at.track_id
GROUP BY a.id, a.name, a.subscribers
ORDER BY tracks DESC
LIMIT 1000;
