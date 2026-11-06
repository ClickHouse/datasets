-- Searching eighty thousand books. This is a plain scan of the text column - no index - which is
-- the kind of thing a columnar engine is unreasonably good at: the other twenty columns are never
-- read, so the query touches only the prose.
SELECT
    title, authors[1] AS author, downloads,
    countMatches(text, 'whale') AS mentions
FROM gutenberg_books FINAL
WHERE text != '' AND position(text, 'whale') > 0
ORDER BY mentions DESC
LIMIT 15;
