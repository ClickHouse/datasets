-- The busiest labels by number of releases issued, and how long each has been at it.
SELECT
    l.name AS label,
    count() AS releases,
    min(c.date_year) AS first_year,
    max(c.date_year) AS last_year,
    uniqExact(rl.catalog_number) AS catalogue_numbers
FROM musicbrainz_release_label AS rl
INNER JOIN musicbrainz_label AS l ON l.id = rl.label
LEFT JOIN musicbrainz_release_country AS c ON c.release = rl.release
GROUP BY label
ORDER BY releases DESC
LIMIT 1000;
