-- What is here: plays per channel, the window each was collected over, and how varied it is.
--
-- Nine days, 25 August to 3 September 2023, and nothing outside them. `live` is SomaFM's
-- special-event channel - it was carrying DEF CON 31 - and logs one row per set, not per song.
SELECT
    p.channel,
    any(c.title) AS channel_title,
    any(c.genre) AS genre,
    count() AS plays,
    uniqExact(artist, title) AS distinct_songs,
    uniqExact(artist) AS artists,
    min(played_at) AS first,
    max(played_at) AS last
FROM somafm_plays AS p
LEFT JOIN somafm_channels AS c ON c.id = p.channel
GROUP BY p.channel
ORDER BY plays DESC;
