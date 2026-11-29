-- How fast the literature grows: GEOROC references per publication decade
-- And how many of them carry a DOI, which before the 2000s is mostly a matter of publishers
-- having assigned them retrospectively.
SELECT intDiv(year, 10) * 10 AS decade,
       count() AS papers,
       round(countIf(doi != '') / count(), 2) AS with_doi
FROM georoc_references
WHERE year IS NOT NULL
GROUP BY decade
ORDER BY decade;
