-- How long songs are. The three-minute single is still the shape of the distribution, but the tail
-- is long: anything past twenty minutes is usually a mix, a set or an album uploaded whole.
SELECT
    intDiv(runtime_seconds, 30) * 30 AS seconds,
    count() AS tracks,
    bar(count(), 0, 4000000, 60) AS chart
FROM omdb_tracks
WHERE runtime_seconds BETWEEN 30 AND 900
GROUP BY seconds
ORDER BY seconds;
