-- Papers by year, and how much of the full source has been fetched.
--
-- The distinct categories are counted with the -Array combinator. `uniqExact(arrayJoin(...))`
-- would multiply every row by the number of categories on it, so `papers` would count each
-- paper once per category it is filed under.
SELECT toYear(created) AS year, count() AS papers,
       uniqExactArray(categories) AS categories,
       round(avg(length(abstract))) AS avg_abstract_chars,
       round(avg(length(versions.version)), 2) AS avg_versions
FROM arxiv_papers WHERE created > toDate('1991-01-01')
GROUP BY year ORDER BY year;
