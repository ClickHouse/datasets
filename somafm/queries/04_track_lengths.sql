-- How long a song lasts on each channel, from the gap to the next play on the same channel.
--
-- The source has no durations, so this infers them. Gaps over 30 minutes are the collector being
-- down (all channels lost about eleven hours from 2023-08-31 23:59), not a 30-minute song, and are
-- left out; so is `live`, which logs DJ sets.
SELECT
    channel,
    count() AS songs,
    round(quantile(0.5)(gap) / 60, 1) AS median_minutes,
    round(quantile(0.9)(gap) / 60, 1) AS p90_minutes
FROM
(
    SELECT
        channel,
        played_at,
        leadInFrame(played_at) OVER (PARTITION BY channel ORDER BY played_at
            ROWS BETWEEN CURRENT ROW AND 1 FOLLOWING) - played_at AS gap
    FROM somafm_plays
    WHERE channel != 'live'
)
WHERE gap > 0 AND gap <= 1800
GROUP BY channel
ORDER BY median_minutes DESC;
