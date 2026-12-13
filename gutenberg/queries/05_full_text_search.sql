-- Searching eighty thousand books. `hasToken` reads the text index on `text` and never touches
-- the prose of a book that cannot contain the word; `countMatches` then runs only on the books
-- that do, which is the cheap half of the work. Case-insensitively, so Moby-Dick's capitalised
-- "Whale" counts - the index folds the token and the search term alike.
SELECT
    title, authors[1] AS author, downloads,
    countMatchesCaseInsensitive(text, 'whale') AS mentions
FROM gutenberg_books FINAL
WHERE hasToken(text, 'whale')
ORDER BY mentions DESC
LIMIT 1000;
