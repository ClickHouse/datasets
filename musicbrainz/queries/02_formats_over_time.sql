-- What music was sold on, by year of release: the vinyl decline, the CD's rise and fall, the cassette
-- interlude, and digital media arriving. One row per medium, so a 3-CD box counts three times.
SELECT
    c.date_year AS year,
    f.name AS format,
    count() AS media
FROM musicbrainz_medium AS m
INNER JOIN musicbrainz_release_country AS c ON c.release = m.release
INNER JOIN musicbrainz_medium_format AS f ON f.id = m.format
WHERE year BETWEEN 1950 AND toYear(today())
GROUP BY year, format
HAVING media > 200
ORDER BY year, media DESC;
