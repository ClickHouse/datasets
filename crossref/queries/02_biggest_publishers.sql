-- The concentration of the scholarly record: a handful of publishers hold most of it.
SELECT
    publisher,
    count() AS works,
    round(100 * count() / (SELECT count() FROM datasets.crossref_works), 2) AS pct,
    uniqExact(container_title) AS venues,
    round(avg(is_referenced_by_count), 1) AS avg_citations
FROM datasets.crossref_works
GROUP BY publisher
ORDER BY works DESC
LIMIT 30;
