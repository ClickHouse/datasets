-- How many editions Open Library knows per publication year, and how many carry an ISBN.
--
-- The ISBN arrived in 1970 (from the British SBN of 1967) and the 13-digit form in 2007, and the
-- catalogue shows both. The recent dip is not fewer books: catalogues fill in with a lag.
SELECT
    publish_year AS year,
    count() AS editions,
    round(100 * countIf(notEmpty(isbn_10) OR notEmpty(isbn_13)) / count(), 1) AS with_isbn_pct,
    round(100 * countIf(notEmpty(isbn_13)) / count(), 1) AS with_isbn13_pct
FROM openlibrary_editions
WHERE publish_year BETWEEN 1900 AND 2025
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'editions';
