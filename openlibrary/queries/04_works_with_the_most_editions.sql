-- The works with the most editions: the books printed, reprinted and translated the most.
--
-- An edition names its work in `works`. The count is of editions Open Library has records for,
-- which favours books in the big library catalogues it imported from. The list is also honest about
-- what the catalogue has taken in from booksellers' feeds: print-on-demand notebooks, planners and
-- puzzle books, each a 'work' with thousands of near-identical editions, sit among the classics.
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
    GROUP BY work ORDER BY editions DESC LIMIT 1000) AS e
LEFT JOIN openlibrary_works AS w ON w.key = e.work
LEFT JOIN openlibrary_authors AS a ON a.key = w.authors[1]
ORDER BY e.editions DESC;
