-- Gutenberg's catalogue is overwhelmingly a long tail: a handful of books are read constantly and
-- most are barely touched. Downloads bucketed by order of magnitude.
SELECT
    multiIf(downloads = 0, '0',
            downloads < 10, '1-9',
            downloads < 100, '10-99',
            downloads < 1000, '100-999',
            downloads < 10000, '1k-10k', '10k+') AS band,
    count() AS books,
    round(100 * count() / sum(count()) OVER (), 1) AS pct,
    bar(count(), 0, 40000, 40) AS chart
FROM gutenberg_books FINAL
GROUP BY band
ORDER BY min(downloads);
