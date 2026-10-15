-- Papers by year, and how much of the full source has been fetched.
SELECT toYear(created) AS year, count() AS papers,
       uniqExact(arrayJoin(categories)) AS categories,
       round(avg(length(abstract))) AS avg_abstract_chars,
       round(avg(length(versions.version)), 2) AS avg_versions
FROM arxiv_papers WHERE created > toDate('1991-01-01')
GROUP BY year ORDER BY year;
