-- What people actually read. Downloads are counted over the thirty days before the catalogue was
-- generated, so this is current popularity rather than a lifetime total.
SELECT
    book_id, title, authors[1] AS author, language, downloads,
    reading_ease,
    formatReadableSize(length(text)) AS size
FROM gutenberg_books FINAL
WHERE type = 'Text'
ORDER BY downloads DESC
LIMIT 1000;
