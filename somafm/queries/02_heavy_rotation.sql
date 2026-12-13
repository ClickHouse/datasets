-- The song each channel played most in the nine days: how tight its rotation is. On a channel
-- with ~250 plays a day, a song heard on all nine days is in heavy rotation.
SELECT
    channel,
    artist,
    title,
    count() AS plays,
    uniqExact(toDate(played_at)) AS days_heard
FROM somafm_plays
WHERE channel != 'live'
GROUP BY channel, artist, title
ORDER BY plays DESC
LIMIT 1 BY channel
LIMIT 1000;
