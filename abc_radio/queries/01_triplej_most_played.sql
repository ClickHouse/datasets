-- triple j's most played songs, year by year: the three a year it could not stop playing.
SELECT year, artist, title, plays
FROM
(
    SELECT toYear(toTimeZone(played_time, 'Australia/Sydney')) AS year, recording_id,
           any(artist) AS artist, any(title) AS title, count() AS plays
    FROM abc_radio_plays FINAL
    WHERE station = 'triplej'
    GROUP BY year, recording_id
)
ORDER BY year, plays DESC
LIMIT 3 BY year
