-- The citation graph, from the reference lists themselves rather than Crossref's counters: which of
-- the loaded works are cited most often by the other loaded works. Coverage depends on how much of
-- the corpus is loaded, and on the publisher having deposited references at all.
SELECT
    r.ref_doi AS doi,
    count() AS cited_by_loaded_works,
    any(w.title) AS title,
    any(w.container_title) AS venue
FROM datasets.crossref_references AS r
LEFT JOIN datasets.crossref_works AS w ON w.doi = r.ref_doi
WHERE notEmpty(r.ref_doi)
GROUP BY doi
ORDER BY cited_by_loaded_works DESC
LIMIT 30;
