-- Box sets, DJ mixes and complete-works editions.
SELECT
    r.title,
    r.track_count,
    arrayStringConcat(arrayMap(x -> x.2, r.artists), ', ') AS artists,
    toYear(r.released_date) AS year,
    formatReadableTimeDelta(sum(t.duration_seconds)) AS total_time
FROM discogs_releases AS r
INNER JOIN discogs_tracks AS t ON t.release_id = r.id
WHERE r.track_count > 100
GROUP BY r.id, r.title, r.track_count, r.artists, r.released_date
ORDER BY r.track_count DESC
LIMIT 1000;
