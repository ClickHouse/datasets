-- Who paid for it, where the publisher deposited funding metadata.
SELECT
    f.1 AS funder,
    count() AS works,
    uniqExact(publisher) AS publishers,
    round(avg(is_referenced_by_count), 1) AS avg_citations
FROM datasets.crossref_works
ARRAY JOIN funders AS f
GROUP BY funder
ORDER BY works DESC
LIMIT 30;
