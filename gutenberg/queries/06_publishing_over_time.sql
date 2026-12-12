-- Gutenberg's own output since Michael Hart typed in the Declaration of Independence in 1971, and
-- how the collection's languages widened.
SELECT
    toYear(issued) AS year,
    count() AS books_published,
    uniqExact(language) AS languages,
    countIf(language != 'en') AS not_in_english
FROM gutenberg_books FINAL
WHERE issued > toDate32('1971-01-01')
GROUP BY year ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'books_published, not_in_english';
