-- Depositing a reference list is optional, and depositing it with DOIs is a further step. Both vary
-- enormously by publisher, which is the practical limit on any citation analysis built on Crossref.
SELECT
    publisher,
    count() AS works,
    round(countIf(reference_count > 0) / count(), 3) AS deposits_references,
    round(avg(reference_count), 1) AS avg_declared
FROM crossref_works FINAL
WHERE type = 'journal-article'
GROUP BY publisher
HAVING works > 10000
ORDER BY works DESC
LIMIT 1000;
