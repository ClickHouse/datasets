-- The artists with the most distinct recordings. The top of the list is not who you would guess: it
-- is filled by "Various Artists"-style placeholders, traditional attributions and classical composers,
-- because MusicBrainz credits the performance of a work to whoever performed it.
SELECT
    a.name AS artist,
    count() AS recordings,
    uniqExact(r.gid) AS distinct_gids,
    round(avg(r.length) / 1000) AS avg_seconds
FROM musicbrainz_recording AS r
INNER JOIN musicbrainz_artist_credit_name AS n ON n.artist_credit = r.artist_credit
INNER JOIN musicbrainz_artist AS a ON a.id = n.artist
GROUP BY artist
ORDER BY recordings DESC
LIMIT 1000;
