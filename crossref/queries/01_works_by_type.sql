-- What a DOI is, in practice. Journal articles dominate, but the corpus also carries book chapters,
-- preprints (`posted-content`), datasets, dissertations, standards and peer reviews.
SELECT
    type,
    count() AS works,
    round(avg(reference_count), 1) AS avg_references,
    round(avg(is_referenced_by_count), 1) AS avg_citations,
    round(countIf(notEmpty(abstract)) / count(), 3) AS with_abstract
FROM datasets.crossref_works
GROUP BY type
ORDER BY works DESC;
