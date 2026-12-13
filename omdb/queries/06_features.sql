-- Who appears on other people's records most often. Featured credits are kept apart from the main
-- one, so this counts guest appearances rather than catalogue size, with the artist's own tracks
-- alongside for contrast.
SELECT
    a.name AS artist,
    f.featured_on,
    o.own_tracks
FROM (SELECT artist_id, count() AS featured_on FROM omdb_features_track GROUP BY artist_id) AS f
INNER JOIN omdb_artists AS a ON a.id = f.artist_id
LEFT JOIN (SELECT artist_id, count() AS own_tracks FROM omdb_artist_track GROUP BY artist_id) AS o
    ON o.artist_id = f.artist_id
ORDER BY f.featured_on DESC
LIMIT 1000;
