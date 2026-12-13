-- What was being shared: the file types in query hits, counted by distinct file.
--
-- A file is one SHA-1 (results with none, `-`, are left out); the type is the lower-cased extension
-- of the name it was reported under most often.
SELECT
    extension,
    count() AS distinct_files,
    round(100 * distinct_files / sum(distinct_files) OVER (), 1) AS percent,
    formatReadableSize(quantileExact(0.5)(size)) AS median_size
FROM
(
    SELECT
        h.sha1,
        lower(extract(topK(1)(h.name)[1], '\.([A-Za-z0-9]{1,5})$')) AS extension,
        any(h.size) AS size
    FROM gnutella_events
    ARRAY JOIN hits AS h
    WHERE type = 'HIT' AND h.sha1 != '-'
    GROUP BY h.sha1
)
GROUP BY extension
ORDER BY distinct_files DESC
LIMIT 1000;
