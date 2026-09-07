-- What music was pressed on, by year of release. Discogs is a collector's database, so its coverage of
-- vinyl is far better than its coverage of streaming - the shape of this curve is partly the shape of
-- what collectors bother to catalogue.
SELECT
    toYear(released_date) AS year,
    f.1 AS format,
    count() AS releases
FROM discogs_releases
ARRAY JOIN formats AS f
WHERE released_date IS NOT NULL AND year BETWEEN 1950 AND toYear(today())
GROUP BY year, format
HAVING releases > 500
ORDER BY year, releases DESC;
