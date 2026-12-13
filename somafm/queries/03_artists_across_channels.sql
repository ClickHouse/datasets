-- Artists heard on the most different channels: who crosses SomaFM's genre lines.
SELECT
    artist,
    uniqExact(channel) AS channels,
    count() AS plays,
    groupUniqArray(channel) AS on
FROM somafm_plays
WHERE artist != ''
GROUP BY artist
ORDER BY channels DESC, plays DESC
LIMIT 1000;
