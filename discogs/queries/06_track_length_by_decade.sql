-- How long a track is, by decade. The three-minute single, the twelve-inch, the CD's permission to
-- ramble: it is all in here, subject to editors having entered a duration at all.
SELECT
    intDiv(toYear(r.released_date), 10) * 10 AS decade,
    count() AS tracks,
    round(quantile(0.5)(t.duration_seconds)) AS median_seconds,
    round(quantile(0.9)(t.duration_seconds)) AS p90_seconds
FROM discogs_tracks AS t
INNER JOIN discogs_releases AS r ON r.id = t.release_id
WHERE t.duration_seconds BETWEEN 30 AND 3600
  AND r.released_date IS NOT NULL AND decade BETWEEN 1900 AND toYear(today())
GROUP BY decade
ORDER BY decade;
