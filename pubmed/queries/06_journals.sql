-- The journals that publish the most, and how much of what they publish is open at PMC.
SELECT journal,
       count() AS citations,
       round(100 * countIf(notEmpty(pmc)) / count(), 1) AS pct_in_pmc,
       round(avg(length(authors.last_name)), 1) AS mean_authors,
       max(toYear(pub_date)) AS latest_year
FROM pubmed FINAL
WHERE deleted = 0 AND notEmpty(journal)
GROUP BY journal
ORDER BY citations DESC
LIMIT 1000;
