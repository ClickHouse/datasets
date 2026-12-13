-- The most cited works in the corpus, counted from the citation graph itself rather than from the
-- cited_by_count OpenAlex publishes — so the two can be compared.
SELECT w.title, w.publication_year, w.source_name,
       r.citations AS citations_in_graph, w.cited_by_count AS citations_claimed
FROM (
    SELECT referenced_work_id AS id, count() AS citations
    FROM openalex_references
    GROUP BY id
    ORDER BY citations DESC
    LIMIT 1000
) AS r
JOIN openalex_works AS w ON w.id = r.id
ORDER BY citations_in_graph DESC;
