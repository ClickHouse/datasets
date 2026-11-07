-- How much has been digitised, by decade.
--
-- The shape is the programme's funding rather than the history of the press: the National
-- Digital Newspaper Program awards grants state by state, and a state digitises what its
-- libraries hold and what it can get permission for. The 1963 edge is copyright.
SELECT intDiv(toYear(date), 10) * 10 AS decade,
       count() AS pages,
       uniqExact(lccn) AS newspapers,
       formatReadableSize(sum(length(text))) AS text
FROM chronicling_america_pages
GROUP BY decade
ORDER BY decade;
