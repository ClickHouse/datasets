-- The pages everything points at.
--
-- A fifth of all pages are redirects: alternative spellings, former titles, abbreviations,
-- misspellings somebody thought worth catching. The targets with the most of them are the
-- subjects with the most names.
--
-- The redirect target is a title, so this is a self-join of the table on itself. Restricted
-- to one wiki because across all 364 it is a join of 100 million rows against itself.
SELECT redirect AS target,
       count() AS redirects_pointing_here,
       groupArray(5)(title) AS a_few_of_them
FROM wikipedia
WHERE wiki = 'cowiki' AND redirect != ''
GROUP BY target
ORDER BY redirects_pointing_here DESC
LIMIT 20;
