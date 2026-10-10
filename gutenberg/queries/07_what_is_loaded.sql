-- The shape of the dataset: how much of the catalogue is here and how much of it has its text.
SELECT
    count() AS catalogued,
    countIf(text != '') AS with_text,
    round(100 * countIf(text != '') / count(), 1) AS pct_with_text,
    formatReadableSize(sum(length(text))) AS total_text,
    uniqExact(language) AS languages,
    uniqExact(arrayJoin(authors)) AS authors,
    min(issued) AS first_issued,
    max(issued) AS last_issued
FROM gutenberg_books FINAL;
