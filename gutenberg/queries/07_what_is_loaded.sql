-- The shape of the dataset: how much of the catalogue is here and how much of it has its text.
--
-- The authors are counted with the -Array combinator. `uniqExact(arrayJoin(authors))` reads the
-- same but multiplies every row by the number of authors on the book, which inflated the count
-- of books from 79,728 to 107,331 and every other total in this list with it.
SELECT
    count() AS catalogued,
    countIf(text != '') AS with_text,
    round(100 * countIf(text != '') / count(), 1) AS pct_with_text,
    formatReadableSize(sum(length(text))) AS total_text,
    uniqExact(language) AS languages,
    uniqExactArray(authors) AS authors,
    min(issued) AS first_issued,
    max(issued) AS last_issued
FROM gutenberg_books FINAL;
