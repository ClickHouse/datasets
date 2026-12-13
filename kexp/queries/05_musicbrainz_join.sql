-- Where the music KEXP plays comes from, and how old it is - joined to the musicbrainz dataset
-- The artist ids are MusicBrainz artist gids, so the first credited artist's country comes from
-- musicbrainz_artist and musicbrainz_area. The age is the airdate minus the release date KEXP
-- records. Only plays with an artist id count, which in practice means the last several years.
-- MusicBrainz sets an artist's area as precisely as it knows it, so cities (Seattle, London)
-- appear beside countries; resolving them up to a country takes musicbrainz_l_area_area, which is
-- not loaded.
SELECT ar.name AS country,
       count() AS plays,
       uniqExact(p.artist) AS artists,
       round(avgIf(dateDiff('day', p.release_date, toDate(p.airdate)) / 365.25, p.release_date IS NOT NULL), 1) AS avg_age_years
FROM kexp_plays AS p FINAL
INNER JOIN musicbrainz_artist AS a ON a.gid = p.artist_ids[1]
INNER JOIN musicbrainz_area AS ar ON ar.id = a.area
WHERE p.play_type = 'trackplay' AND length(p.artist_ids) > 0
GROUP BY country
ORDER BY plays DESC
LIMIT 1000;
