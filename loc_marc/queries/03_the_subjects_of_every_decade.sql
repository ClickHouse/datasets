-- The most common subject headings among the books of each decade of the twentieth century.
--
-- Only the main heading, before the first ' -- ' subdivision, so "World War, 1939-1945 -- Fiction"
-- and "World War, 1939-1945 -- Campaigns" count together. LC's catalogue reflects what LC acquired
-- and catalogued, which is close to everything published in the US and much from elsewhere.
SELECT
    intDiv(year, 10) * 10 AS decade,
    count() AS books,
    topK(8)(splitByString(' -- ', s)[1]) AS top_subjects
FROM loc_marc_bibliographic
ARRAY JOIN subjects AS s
WHERE collection = 'BooksAll' AND year BETWEEN 1900 AND 2015
GROUP BY decade
ORDER BY decade;
