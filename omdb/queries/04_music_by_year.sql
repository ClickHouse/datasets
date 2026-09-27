-- What the database holds, by the year of the album. The shape says as much about YouTube as about
-- music: the catalogue thins out quickly before the 1990s and explodes after 2015, when uploading
-- everything became the norm.
SELECT
    year,
    count() AS albums,
    uniqExact(type) AS kinds,
    bar(count(), 0, 2000000, 50) AS chart
FROM omdb_albums
WHERE year BETWEEN 1950 AND 2026
GROUP BY year
ORDER BY year;
