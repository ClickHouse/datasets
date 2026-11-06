-- The most cited works, by Crossref's own count of inbound citations.
SELECT
    doi,
    is_referenced_by_count AS citations,
    published,
    type,
    substring(title, 1, 90) AS title,
    container_title AS venue
FROM crossref_works FINAL
ORDER BY citations DESC
LIMIT 1000;
