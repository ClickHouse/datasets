-- The labels with the most releases, and the span they cover.
SELECT
    l.2 AS label,
    count() AS releases,
    min(toYear(released_date)) AS first_year,
    max(toYear(released_date)) AS last_year,
    topK(3)(arrayElement(genres, 1)) AS genres
FROM discogs_releases
ARRAY JOIN labels AS l
WHERE notEmpty(label)
GROUP BY label
ORDER BY releases DESC
LIMIT 1000;
