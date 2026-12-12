-- The growth of the biomedical literature, and of the abstract as a convention: in the 1950s
-- most citations are a title and nothing else, and today almost all carry a summary.
SELECT toYear(pub_date) AS year,
       count() AS citations,
       round(100 * countIf(notEmpty(abstract)) / count(), 1) AS pct_with_abstract,
       round(avg(length(authors.last_name)), 1) AS mean_authors
FROM pubmed FINAL
WHERE deleted = 0 AND year BETWEEN 1950 AND toYear(today())
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'citations';
