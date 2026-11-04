-- The long tail of length. Above a few hours these are usually field recordings, drone works,
-- audiobooks or a data-entry slip, which is itself worth seeing.
SELECT
    formatReadableTimeDelta(r.length / 1000) AS duration,
    r.name AS recording,
    anyHeavy(a.name) AS artist
FROM musicbrainz_recording AS r
LEFT JOIN musicbrainz_artist_credit_name AS n ON n.artist_credit = r.artist_credit
LEFT JOIN musicbrainz_artist AS a ON a.id = n.artist
WHERE r.length IS NOT NULL
GROUP BY r.id, r.length, r.name
ORDER BY r.length DESC
LIMIT 1000;
