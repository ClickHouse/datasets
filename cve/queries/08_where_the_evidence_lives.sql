-- The hosts a CVE record points at, which is a map of where security work actually happens.
--
-- `tags` is the CNA's own classification of the far end - 'patch', 'vendor-advisory', 'exploit'.
-- It is optional and unevenly applied, so an untagged link is "not tagged", not "not a patch".
SELECT
    domain(url) AS host,
    count() AS links,
    uniqExact(cve_id) AS cves,
    countIf(has(tags, 'patch')) AS tagged_patch,
    countIf(has(tags, 'exploit')) AS tagged_exploit,
    countIf(container != 'cna') AS added_by_an_enricher
FROM cve_references
GROUP BY host
ORDER BY links DESC
LIMIT 1000;
