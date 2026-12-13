-- The Hottest 100 winners, by how much airplay they have had across every ABC station since.
-- `countdown` is the countdown a recording placed in, and the ABC stores it on the recording,
-- so every play of a winning song carries it.
SELECT countdown, any(artist) AS artist, any(title) AS title,
       count() AS plays, uniqExact(station) AS stations,
       groupUniqArray(station) AS played_on
FROM abc_radio_plays FINAL
WHERE countdown_position = 1
GROUP BY countdown, recording_id
ORDER BY plays DESC
LIMIT 1000
