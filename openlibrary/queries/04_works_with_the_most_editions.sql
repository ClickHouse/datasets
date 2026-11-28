-- The works with the most editions: the books printed, reprinted and translated the most.
--
-- An edition names its work in `works`. The count is of editions Open Library has records for,
-- which favours books in the big library catalogues it imported from.
SELECT
    w.title,
    e.editions,
    e.languages,
    e.first_year,
    a.name AS first_author
FROM (
    SELECT works[1] AS work, count() AS editions,
           length(groupUniqArrayArray(languages)) AS languages,
           min(publish_year) AS first_year
    FROM openlibrary_editions WHERE notEmpty(works)
    GROUP BY work ORDER BY editions DESC LIMIT 20) AS e
LEFT JOIN openlibrary_works AS w ON w.key = e.work
LEFT JOIN openlibrary_authors AS a ON a.key = w.authors[1]
ORDER BY e.editions DESC;
