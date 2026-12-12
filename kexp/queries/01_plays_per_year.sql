-- Plays per year: songs, airbreaks, and how much of it is linked to MusicBrainz
-- FINAL, as on every query of kexp_plays: it keeps the newest version of each play and drops the
-- deleted ones. The share with a recording id shows when KEXP started cataloguing against
-- MusicBrainz; before that a play is the artist, song and album as the DJ typed them.
SELECT toYear(airdate) AS year,
       countIf(play_type = 'trackplay') AS songs,
       countIf(play_type = 'airbreak') AS airbreaks,
       uniqExactIf(artist, play_type = 'trackplay') AS artists,
       round(countIf(recording_id IS NOT NULL) / countIf(play_type = 'trackplay'), 3) AS with_musicbrainz_id,
       round(countIf(comment != '') / count(), 3) AS with_dj_note
FROM kexp_plays FINAL
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'songs, airbreaks, artists';
