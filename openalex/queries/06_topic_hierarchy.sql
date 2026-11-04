-- Where the literature actually is, by OpenAlex's four-level classification. 4,516 topics sit in
-- 252 subfields, 26 fields and 4 domains, so this rolls a half-billion works up to something
-- readable in one join.
SELECT t.domain_name AS domain, t.field_name AS field,
       count() AS works,
       round(countIf(w.is_oa) / count(), 3) AS oa_share,
       round(avg(w.cited_by_count), 1) AS mean_citations
FROM openalex_works AS w
JOIN openalex_topics AS t ON t.id = w.topic_id
WHERE w.publication_year BETWEEN 2015 AND 2024
GROUP BY domain, field
ORDER BY works DESC
LIMIT 1000;
